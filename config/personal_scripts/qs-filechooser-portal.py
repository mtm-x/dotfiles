#!/usr/bin/env python3
"""xdg-desktop-portal FileChooser backend backed by Quickshell QML (qs -c switcher)."""

import json
import os
import socket
import subprocess
import urllib.parse
import uuid

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

BUS_NAME = "org.freedesktop.impl.portal.desktop.quickshell"
OBJ_PATH = "/org/freedesktop/portal/desktop"
FILECHOOSER_IFACE = "org.freedesktop.impl.portal.FileChooser"
REQUEST_IFACE = "org.freedesktop.impl.portal.Request"

UID = os.getuid()
RUNTIME_DIR = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{UID}"
REQ_DIR = os.path.join(RUNTIME_DIR, "qs-filechooser")
SOCK_PATH = os.path.join(RUNTIME_DIR, "qs-filechooser.sock")
LAST_DIR_FILE = os.path.expanduser("~/.config/hypr-themes/filechooser_last_dir")


def decode_ay(val) -> str:
    if not val:
        return ""
    if isinstance(val, (bytes, bytearray)):
        raw = bytes(val)
    elif isinstance(val, str):
        return val
    else:
        raw = bytes(int(b) for b in val)
    return raw.rstrip(b"\x00").decode("utf-8", errors="surrogateescape")


def path_to_uri(path: str) -> str:
    abs_path = os.path.abspath(path)
    return "file://" + urllib.parse.quote(abs_path, safe="/:@!$&'()*+,;=-._~")


def parse_filters(options):
    parsed = []
    raw_filters = options.get("filters")
    if raw_filters:
        for f in raw_filters:
            label = str(f[0])
            rules = [{"kind": int(r[0]), "pattern": str(r[1])} for r in f[1]]
            parsed.append({"label": label, "rules": rules, "_raw": f})

    current_idx = -1
    cur = options.get("current_filter")
    if cur is not None:
        cur_label = str(cur[0])
        for idx, pf in enumerate(parsed):
            if pf["label"] == cur_label:
                current_idx = idx
                break
        if current_idx == -1:
            rules = [{"kind": int(r[0]), "pattern": str(r[1])} for r in cur[1]]
            parsed.insert(0, {"label": cur_label, "rules": rules, "_raw": cur})
            current_idx = 0
    elif parsed:
        current_idx = 0

    serializable = [{"label": p["label"], "rules": p["rules"]} for p in parsed]
    raw_list = [p["_raw"] for p in parsed]
    return serializable, raw_list, current_idx


def default_start_dir() -> str:
    try:
        with open(LAST_DIR_FILE, "r", encoding="utf-8") as fh:
            d = fh.read().strip()
            if d and os.path.isdir(d):
                return d
    except OSError:
        pass
    home = os.path.expanduser("~")
    dl = os.path.join(home, "Downloads")
    return dl if os.path.isdir(dl) else home


class PortalRequest(dbus.service.Object):
    def __init__(self, bus, handle: str, req_id: str, portal: "QuickshellFileChooserPortal"):
        super().__init__(bus, handle)
        self.req_id = req_id
        self.portal = portal

    @dbus.service.method(REQUEST_IFACE, in_signature="", out_signature="")
    def Close(self):
        self.portal.cancel_from_app(self.req_id)


class QuickshellFileChooserPortal(dbus.service.Object):
    def __init__(self, bus):
        super().__init__(bus, OBJ_PATH)
        self.bus = bus
        self.pending: dict[str, dict] = {}
        os.makedirs(REQ_DIR, exist_ok=True)
        self._setup_socket()

    def _setup_socket(self):
        try:
            if os.path.exists(SOCK_PATH):
                os.unlink(SOCK_PATH)
        except OSError:
            pass
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.bind(SOCK_PATH)
        os.chmod(SOCK_PATH, 0o600)
        self.sock.listen(8)
        self.sock.setblocking(False)
        GLib.io_add_watch(self.sock.fileno(), GLib.IO_IN, self._on_socket_ready)

    def _on_socket_ready(self, _fd, _cond):
        while True:
            try:
                conn, _ = self.sock.accept()
            except BlockingIOError:
                break
            except OSError:
                break
            try:
                conn.settimeout(1.0)
                chunks = []
                while True:
                    data = conn.recv(65536)
                    if not data:
                        break
                    chunks.append(data)
                raw = b"".join(chunks).decode("utf-8", errors="replace").strip()
                if raw:
                    msg = json.loads(raw)
                    self._handle_response(msg)
            except Exception:
                pass
            finally:
                try:
                    conn.close()
                except OSError:
                    pass
        return True

    def _cleanup_req(self, req_id: str):
        info = self.pending.pop(req_id, None)
        if not info:
            return None
        try:
            info["req_obj"].remove_from_connection()
        except Exception:
            pass
        req_file = info.get("req_file")
        if req_file and os.path.exists(req_file):
            try:
                os.unlink(req_file)
            except OSError:
                pass
        return info

    def _handle_response(self, msg: dict):
        req_id = str(msg.get("id", ""))
        info = self._cleanup_req(req_id)
        if not info:
            return
        status = int(msg.get("status", 1))
        paths = msg.get("paths") or []
        filter_idx = int(msg.get("filter_idx", -1))

        if status == 0 and paths:
            uris = []
            if info["mode"] == "save_files":
                target_dir = paths[0]
                for fname in info.get("save_files") or []:
                    uris.append(dbus.String(path_to_uri(os.path.join(target_dir, fname))))
            else:
                for p in paths:
                    uris.append(dbus.String(path_to_uri(p)))
            results = dbus.Dictionary(
                {
                    "uris": dbus.Array(uris, signature="s"),
                    "writable": dbus.Boolean(True),
                },
                signature="sv",
            )
            raw_filters = info.get("raw_filters") or []
            if 0 <= filter_idx < len(raw_filters):
                results["current_filter"] = raw_filters[filter_idx]
            info["reply_cb"](dbus.UInt32(0), results)
        else:
            info["reply_cb"](dbus.UInt32(status if status in (1, 2) else 1), dbus.Dictionary({}, signature="sv"))

    def cancel_from_app(self, req_id: str):
        info = self._cleanup_req(req_id)
        if not info:
            return
        try:
            subprocess.Popen(
                ["qs", "-c", "switcher", "ipc", "call", "filechooser", "cancel", req_id],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        except OSError:
            pass
        info["reply_cb"](dbus.UInt32(2), dbus.Dictionary({}, signature="sv"))

    def _launch_ui(self, handle, title, mode, options, reply_cb, error_cb):
        req_id = uuid.uuid4().hex[:12]
        filters, raw_filters, current_filter_idx = parse_filters(options)

        start_dir = decode_ay(options.get("current_folder"))
        current_file = decode_ay(options.get("current_file"))
        current_name = str(options.get("current_name", "")) if "current_name" in options else ""
        if current_file:
            if not start_dir:
                start_dir = os.path.dirname(current_file)
            if not current_name:
                current_name = os.path.basename(current_file)
        if not start_dir or not os.path.isdir(start_dir):
            start_dir = default_start_dir()

        save_files = []
        if mode == "save_files" and "files" in options:
            save_files = [decode_ay(f) for f in options["files"]]

        accept_label = str(options.get("accept_label", "")) if "accept_label" in options else ""
        accept_label = accept_label.replace("_", "")
        if not accept_label:
            accept_label = {
                "open": "Open",
                "folder": "Select Folder",
                "save": "Save",
                "save_files": "Save Here",
            }.get(mode, "Open")

        req_payload = {
            "id": req_id,
            "mode": mode,
            "title": str(title) or {
                "open": "Open File",
                "folder": "Select Folder",
                "save": "Save File",
                "save_files": "Save Files",
            }.get(mode, "Select File"),
            "acceptLabel": accept_label,
            "multiple": bool(options.get("multiple", False)),
            "directory": mode in ("folder", "save_files"),
            "startDir": os.path.abspath(start_dir),
            "currentName": current_name,
            "saveFiles": save_files,
            "filters": filters,
            "currentFilterIdx": current_filter_idx,
        }

        req_file = os.path.join(REQ_DIR, f"{req_id}.req.json")
        with open(req_file, "w", encoding="utf-8") as fh:
            json.dump(req_payload, fh, ensure_ascii=False)

        req_obj = PortalRequest(self.bus, handle, req_id, self)
        self.pending[req_id] = {
            "req_obj": req_obj,
            "req_file": req_file,
            "mode": mode,
            "save_files": save_files,
            "raw_filters": raw_filters,
            "reply_cb": reply_cb,
            "error_cb": error_cb,
        }

        try:
            proc = subprocess.Popen(
                ["qs", "-c", "switcher", "ipc", "call", "filechooser", "open", req_file],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )

            def _on_ipc_exit(_pid, status):
                if os.waitstatus_to_exitcode(status) != 0 and req_id in self.pending:
                    info = self._cleanup_req(req_id)
                    if info:
                        info["reply_cb"](dbus.UInt32(2), dbus.Dictionary({}, signature="sv"))

            GLib.child_watch_add(proc.pid, _on_ipc_exit)
        except OSError:
            info = self._cleanup_req(req_id)
            if info:
                info["reply_cb"](dbus.UInt32(2), dbus.Dictionary({}, signature="sv"))

    @dbus.service.method(
        FILECHOOSER_IFACE,
        in_signature="osssa{sv}",
        out_signature="ua{sv}",
        async_callbacks=("reply_cb", "error_cb"),
    )
    def OpenFile(self, handle, app_id, parent_window, title, options, reply_cb, error_cb):
        mode = "folder" if bool(options.get("directory", False)) else "open"
        self._launch_ui(handle, title, mode, options, reply_cb, error_cb)

    @dbus.service.method(
        FILECHOOSER_IFACE,
        in_signature="osssa{sv}",
        out_signature="ua{sv}",
        async_callbacks=("reply_cb", "error_cb"),
    )
    def SaveFile(self, handle, app_id, parent_window, title, options, reply_cb, error_cb):
        self._launch_ui(handle, title, "save", options, reply_cb, error_cb)

    @dbus.service.method(
        FILECHOOSER_IFACE,
        in_signature="osssa{sv}",
        out_signature="ua{sv}",
        async_callbacks=("reply_cb", "error_cb"),
    )
    def SaveFiles(self, handle, app_id, parent_window, title, options, reply_cb, error_cb):
        self._launch_ui(handle, title, "save_files", options, reply_cb, error_cb)


def main():
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    _name = dbus.service.BusName(BUS_NAME, bus)
    _portal = QuickshellFileChooserPortal(bus)
    loop = GLib.MainLoop()
    loop.run()


if __name__ == "__main__":
    main()
