#!/usr/bin/env python3
"""Shared backend for Quickshell QML FileChooser & FileManager.

Supports both:
  - Persistent stdio JSON-lines worker mode (`worker`) -> ~1ms per op, 0 spawn lag
  - One-shot CLI subcommands (`list`, `places`, `paste`, `respond`, etc.)
"""

import datetime
import fnmatch
import json
import mimetypes
import os
import shutil
import socket
import subprocess
import sys
import time
import urllib.parse
from pathlib import Path

UID = os.getuid()
RUNTIME_DIR = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{UID}"
GVFS_DIR = os.path.join(RUNTIME_DIR, "gvfs")
SOCK_PATH = os.path.join(RUNTIME_DIR, "qs-filechooser.sock")
STATE_DIR = os.path.expanduser("~/.config/hypr-themes")
LAST_DIR_FILE = os.path.join(STATE_DIR, "filechooser_last_dir")
BOOKMARKS_FILE = os.path.join(STATE_DIR, "filemanager_bookmarks.json")
TRASH_DIR = os.path.expanduser("~/.local/share/Trash")
TRASH_FILES_DIR = os.path.join(TRASH_DIR, "files")
TRASH_INFO_DIR = os.path.join(TRASH_DIR, "info")

IMAGE_EXTS = {
    ".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".svg", ".ico", ".avif", ".tiff", ".tif"
}
VIDEO_EXTS = {".mp4", ".mkv", ".webm", ".mov", ".avi", ".flv", ".wmv", ".m4v"}
AUDIO_EXTS = {".mp3", ".flac", ".ogg", ".opus", ".wav", ".m4a", ".aac"}
ARCHIVE_EXTS = {".zip", ".tar", ".gz", ".xz", ".bz2", ".zst", ".7z", ".rar", ".tgz"}
CODE_EXTS = {
    ".py", ".js", ".ts", ".tsx", ".jsx", ".qml", ".lua", ".sh", ".bash", ".zsh",
    ".c", ".h", ".cpp", ".hpp", ".rs", ".go", ".java", ".kt", ".rb", ".php",
    ".html", ".css", ".scss", ".json", ".jsonc", ".yaml", ".yml", ".toml",
    ".xml", ".ini", ".conf", ".rasi", ".sql", ".md", ".txt", ".csv", ".env",
    ".service", ".portal", ".desktop", ".nix", ".vim", ".cmake", ".mk",
}

_GIO = None
_VOL_MONITOR = None


def get_gio():
    global _GIO, _VOL_MONITOR
    if _GIO is None:
        try:
            from gi.repository import Gio  # type: ignore
            _GIO = Gio
            _VOL_MONITOR = Gio.VolumeMonitor.get()
        except Exception:
            _GIO = False
            _VOL_MONITOR = None
    return (_GIO if _GIO else None), _VOL_MONITOR


def human_size(n: int) -> str:
    if n < 0:
        return "—"
    if n < 1024:
        return f"{n} B"
    val = float(n)
    for unit in ("KB", "MB", "GB", "TB"):
        val /= 1024.0
        if val < 1024.0 or unit == "TB":
            return f"{val:.1f} {unit}" if val < 100 else f"{val:.0f} {unit}"
    return f"{n} B"


def human_mtime(ts: float) -> str:
    if not ts or ts <= 0:
        return "—"
    try:
        dt = datetime.datetime.fromtimestamp(ts)
        now = datetime.datetime.now()
        if dt.date() == now.date():
            return dt.strftime("Today %H:%M")
        if dt.year == now.year:
            return dt.strftime("%b %d %H:%M")
        return dt.strftime("%Y-%m-%d")
    except Exception:
        return "—"


def is_gvfs_path(path: str) -> bool:
    if not path:
        return False
    ap = os.path.abspath(path)
    return ap.startswith(GVFS_DIR + "/") or ap == GVFS_DIR


def path_to_uri(path: str) -> str:
    abs_path = os.path.abspath(path)
    return "file://" + urllib.parse.quote(abs_path, safe="/:@!$&'()*+,;=-._~")


def matches_filter(name: str, is_dir: bool, filt: dict | None) -> bool:
    if is_dir or not filt:
        return True
    rules = filt.get("rules") or []
    if not rules:
        return True
    lower = name.lower()
    mime_guess, _ = mimetypes.guess_type(name)
    for rule in rules:
        kind = rule.get("kind", 0)
        pat = rule.get("pattern", "")
        if not pat or pat in ("*", "*/*", "*.*"):
            return True
        if kind == 0:
            if fnmatch.fnmatch(lower, pat.lower()) or fnmatch.fnmatch(name, pat):
                return True
        elif kind == 1:
            if mime_guess:
                if pat.endswith("/*"):
                    if mime_guess.startswith(pat[:-1]):
                        return True
                elif mime_guess == pat:
                    return True
    return False


def classify(name: str, is_dir: bool):
    if is_dir:
        return "folder", False, False
    ext = Path(name).suffix.lower()
    if ext in IMAGE_EXTS:
        return "image", True, False
    if ext in VIDEO_EXTS:
        return "video", False, False
    if ext in AUDIO_EXTS:
        return "audio", False, False
    if ext in ARCHIVE_EXTS:
        return "archive", False, False
    if ext == ".pdf":
        return "pdf", False, False
    if ext in CODE_EXTS or name.lower() in {"makefile", "dockerfile", "license", "readme"}:
        return "code", False, True
    mime, _ = mimetypes.guess_type(name)
    if mime:
        if mime.startswith("image/"):
            return "image", True, False
        if mime.startswith("video/"):
            return "video", False, False
        if mime.startswith("audio/"):
            return "audio", False, False
        if mime.startswith("text/"):
            return "code", False, True
    return "file", False, False


def build_entry(name: str, full_path: str, is_dir: bool, is_link: bool, size: int, mtime: float) -> dict:
    kind, is_img, is_text = classify(name, is_dir)
    ext = Path(name).suffix.lower().lstrip(".") if not is_dir else ""
    return {
        "name": name,
        "path": full_path,
        "isDir": is_dir,
        "isLink": is_link,
        "size": size,
        "sizeStr": "—" if is_dir else human_size(size),
        "mtime": mtime,
        "mtimeStr": human_mtime(mtime),
        "ext": ext,
        "kind": kind,
        "isImage": is_img,
        "isText": is_text,
    }


def op_list(args: list[str]) -> dict:
    raw_dir = args[0] if len(args) > 0 and args[0] else os.path.expanduser("~")
    show_hidden = (str(args[1]) == "1") if len(args) > 1 else False
    sort_by = str(args[2]) if len(args) > 2 else "name"
    sort_desc = (str(args[3]) == "1") if len(args) > 3 else False
    dirs_only = (str(args[4]) == "1") if len(args) > 4 else False
    filt = None
    if len(args) > 5 and args[5]:
        if isinstance(args[5], dict):
            filt = args[5]
        else:
            try:
                filt = json.loads(args[5])
            except Exception:
                filt = None

    target = os.path.abspath(os.path.expanduser(raw_dir))
    if target == TRASH_FILES_DIR:
        os.makedirs(TRASH_FILES_DIR, exist_ok=True)
    if not os.path.isdir(target):
        target = os.path.expanduser("~")

    gvfs = is_gvfs_path(target)
    in_trash = (target == TRASH_FILES_DIR or target.startswith(TRASH_FILES_DIR + "/"))
    entries = []
    error_msg = ""
    try:
        with os.scandir(target) as it:
            for de in it:
                name = de.name
                if not show_hidden and name.startswith("."):
                    continue
                try:
                    is_link = de.is_symlink()
                    is_dir = de.is_dir(follow_symlinks=True)
                    if dirs_only and not is_dir:
                        continue
                    if not matches_filter(name, is_dir, filt):
                        continue
                    try:
                        st = de.stat(follow_symlinks=True)
                        size = 0 if is_dir else st.st_size
                        mtime = st.st_mtime
                    except OSError:
                        size = 0
                        mtime = 0
                except OSError:
                    continue
                entries.append(build_entry(name, os.path.join(target, name), is_dir, is_link, size, mtime))
    except OSError as exc:
        error_msg = str(exc)

    def sort_key(item):
        if sort_by == "mtime":
            return (item["mtime"], item["name"].lower())
        if sort_by == "size":
            return (item["size"], item["name"].lower())
        if sort_by == "type":
            return (item["ext"], item["name"].lower())
        return (item["name"].lower(),)

    dirs = [e for e in entries if e["isDir"]]
    files = [e for e in entries if not e["isDir"]]
    dirs.sort(key=sort_key, reverse=sort_desc)
    files.sort(key=sort_key, reverse=sort_desc)

    parent = os.path.dirname(target)
    if parent == target or target == TRASH_FILES_DIR:
        parent = ""

    disk_free = ""
    if not gvfs:
        try:
            usage = shutil.disk_usage(target)
            disk_free = f"{human_size(usage.free)} free"
        except OSError:
            pass

    if not gvfs and not in_trash:
        try:
            os.makedirs(STATE_DIR, exist_ok=True)
            with open(LAST_DIR_FILE, "w", encoding="utf-8") as fh:
                fh.write(target + "\n")
        except OSError:
            pass

    return {
        "dir": target,
        "parent": parent,
        "error": error_msg,
        "isGvfs": gvfs,
        "inTrash": in_trash,
        "diskFree": disk_free,
        "entries": dirs + files,
    }


def load_bookmarks() -> list[dict]:
    try:
        with open(BOOKMARKS_FILE, "r", encoding="utf-8") as fh:
            raw = json.load(fh)
        if isinstance(raw, list):
            out = []
            for p in raw:
                if isinstance(p, str) and os.path.isdir(p):
                    out.append({"label": os.path.basename(p) or p, "icon": "󰃀", "path": p})
            return out
    except Exception:
        pass
    return []


def save_bookmarks(paths: list[str]) -> None:
    os.makedirs(STATE_DIR, exist_ok=True)
    with open(BOOKMARKS_FILE, "w", encoding="utf-8") as fh:
        json.dump(paths, fh, indent=2, ensure_ascii=False)


def detect_devices() -> list[dict]:
    devices = []
    seen_uris = set()
    seen_paths = set()

    _gio, vm = get_gio()
    if vm is not None:
        try:
            for m in vm.get_mounts():
                root = m.get_root()
                uri = root.get_uri() if root else ""
                path = root.get_path() if root else ""
                name = m.get_name() or (os.path.basename(path) if path else uri)
                if not uri and not path:
                    continue
                if path in ("/", "/boot", "/boot/efi", "/home") or (path and path.startswith(("/usr", "/var", "/efi"))):
                    continue
                is_mtp = uri.startswith(("mtp://", "gphoto2://"))
                icon = "󰄜" if is_mtp else ("󰒍" if uri.startswith(("sftp://", "smb://", "ftp://")) else "󰕓")
                devices.append({
                    "label": name,
                    "icon": icon,
                    "path": path or "",
                    "uri": uri,
                    "device": "",
                    "mounted": True,
                    "isMtp": is_mtp,
                    "canUnmount": bool(m.can_unmount()),
                })
                if uri:
                    seen_uris.add(uri)
                if path:
                    seen_paths.add(os.path.abspath(path))

            for v in vm.get_volumes():
                if v.get_mount() is not None or not v.can_mount():
                    continue
                act = v.get_activation_root()
                uri = act.get_uri() if act else ""
                unix_dev = v.get_identifier("unix-device") or ""
                name = v.get_name() or unix_dev or uri
                if uri and uri in seen_uris:
                    continue
                is_mtp = uri.startswith(("mtp://", "gphoto2://")) or "mtp" in (v.get_identifier("class") or "").lower()
                drive = v.get_drive()
                if not is_mtp and drive is not None and not drive.is_removable():
                    continue
                icon = "󰄜" if is_mtp else "󰕓"
                devices.append({
                    "label": name,
                    "icon": icon,
                    "path": "",
                    "uri": uri,
                    "device": unix_dev,
                    "mounted": False,
                    "isMtp": is_mtp,
                    "canUnmount": False,
                })
                if uri:
                    seen_uris.add(uri)
        except Exception:
            pass

    if os.path.isdir(GVFS_DIR):
        try:
            for de in sorted(os.scandir(GVFS_DIR), key=lambda d: d.name.lower()):
                if de.is_dir():
                    real = os.path.abspath(de.path)
                    if real not in seen_paths:
                        seen_paths.add(real)
                        is_mtp = de.name.startswith(("mtp:", "gphoto2:"))
                        label = de.name
                        if "host=" in label:
                            label = urllib.parse.unquote(label.split("host=", 1)[1]).replace("_", " ")
                        devices.append({
                            "label": label,
                            "icon": "󰄜" if is_mtp else "󰒍",
                            "path": real,
                            "uri": "",
                            "device": "",
                            "mounted": True,
                            "isMtp": is_mtp,
                            "canUnmount": True,
                        })
        except OSError:
            pass

    user = os.environ.get("USER", "")
    media_root = os.path.join("/run/media", user)
    if user and os.path.isdir(media_root):
        try:
            for de in sorted(os.scandir(media_root), key=lambda d: d.name.lower()):
                if de.is_dir():
                    real = os.path.abspath(de.path)
                    if real not in seen_paths:
                        seen_paths.add(real)
                        devices.append({
                            "label": de.name,
                            "icon": "󰕓",
                            "path": real,
                            "uri": "",
                            "device": "",
                            "mounted": True,
                            "isMtp": False,
                            "canUnmount": True,
                        })
        except OSError:
            pass

    return devices


def op_places(_args: list[str]) -> dict:
    home = os.path.expanduser("~")
    candidates = [
        ("Home", "󰋜", home),
        ("Desktop", "󰧨", os.path.join(home, "Desktop")),
        ("Downloads", "󰇚", os.path.join(home, "Downloads")),
        ("Documents", "󰈙", os.path.join(home, "Documents")),
        ("Pictures", "󰉏", os.path.join(home, "Pictures")),
        ("Videos", "󰕧", os.path.join(home, "Videos")),
        ("Music", "󰝚", os.path.join(home, "Music")),
        ("Config", "󰒓", os.path.join(home, ".config")),
        ("Root", "󰋊", "/"),
    ]
    places = []
    seen = set()
    for label, icon, path in candidates:
        real = os.path.abspath(path)
        if real not in seen and os.path.isdir(real):
            seen.add(real)
            places.append({"label": label, "icon": icon, "path": real, "isTrash": False, "badge": 0})

    trash_count = 0
    try:
        os.makedirs(TRASH_FILES_DIR, exist_ok=True)
        with os.scandir(TRASH_FILES_DIR) as it:
            trash_count = sum(1 for _ in it)
    except OSError:
        trash_count = 0
    places.append({
        "label": "Trash",
        "icon": "󰩺",
        "path": TRASH_FILES_DIR,
        "isTrash": True,
        "badge": trash_count,
    })

    return {
        "places": places,
        "bookmarks": load_bookmarks(),
        "devices": detect_devices(),
    }


def op_mount(args: list[str]) -> dict:
    uri = args[0] if len(args) > 0 else ""
    dev = args[1] if len(args) > 1 else ""
    if not uri and not dev:
        return {"ok": False, "error": "No device URI or block path"}
    cmd = ["gio", "mount", uri] if uri else ["gio", "mount", "-d", dev]
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=20)
        if res.returncode != 0 and "already mounted" not in (res.stderr or "").lower():
            return {"ok": False, "error": (res.stderr or res.stdout or "Mount failed").strip()}
    except Exception as exc:
        return {"ok": False, "error": str(exc)}

    mounted_path = ""
    for d in detect_devices():
        if d["mounted"] and d["path"]:
            if (uri and d["uri"] == uri) or (not uri and d["path"]):
                mounted_path = d["path"]
                break
    if not mounted_path and os.path.isdir(GVFS_DIR):
        for de in os.scandir(GVFS_DIR):
            if de.is_dir():
                mounted_path = de.path
                break
    return {"ok": True, "path": mounted_path}


def op_unmount(args: list[str]) -> dict:
    target = args[0] if args else ""
    if not target:
        return {"ok": False, "error": "Missing mount target"}
    try:
        res = subprocess.run(["gio", "mount", "-u", target], capture_output=True, text=True, timeout=15)
        if res.returncode != 0:
            return {"ok": False, "error": (res.stderr or res.stdout or "Unmount failed").strip()}
        return {"ok": True}
    except Exception as exc:
        return {"ok": False, "error": str(exc)}


def op_mkdir(args: list[str]) -> dict:
    if len(args) < 2:
        return {"ok": False, "error": "Missing arguments"}
    parent, name = args[0], args[1].strip()
    if not name or "/" in name or name in {".", ".."}:
        return {"ok": False, "error": "Invalid folder name"}
    target = os.path.join(parent, name)
    try:
        if is_gvfs_path(target):
            res = subprocess.run(["gio", "mkdir", target], capture_output=True, text=True, timeout=15)
            if res.returncode != 0:
                return {"ok": False, "error": (res.stderr or "mkdir failed").strip()}
        else:
            os.makedirs(target, exist_ok=False)
        return {"ok": True, "path": target}
    except OSError as exc:
        return {"ok": False, "error": str(exc)}


def op_touch(args: list[str]) -> dict:
    if len(args) < 2:
        return {"ok": False, "error": "Missing arguments"}
    parent, name = args[0], args[1].strip()
    if not name or "/" in name or name in {".", ".."}:
        return {"ok": False, "error": "Invalid file name"}
    target = os.path.join(parent, name)
    if os.path.exists(target):
        return {"ok": False, "error": "File already exists"}
    try:
        with open(target, "wb"):
            pass
        return {"ok": True, "path": target}
    except OSError as exc:
        return {"ok": False, "error": str(exc)}


def op_rename(args: list[str]) -> dict:
    if len(args) < 2:
        return {"ok": False, "error": "Missing arguments"}
    src = os.path.abspath(args[0])
    new_name = args[1].strip()
    if not new_name or "/" in new_name or new_name in {".", ".."}:
        return {"ok": False, "error": "Invalid name"}
    dst = os.path.join(os.path.dirname(src), new_name)
    if src == dst:
        return {"ok": True, "path": dst}
    if os.path.exists(dst):
        return {"ok": False, "error": "Target already exists"}
    try:
        if is_gvfs_path(src) or is_gvfs_path(dst):
            res = subprocess.run(["gio", "move", src, dst], capture_output=True, text=True, timeout=30)
            if res.returncode != 0:
                return {"ok": False, "error": (res.stderr or "Rename failed").strip()}
        else:
            os.rename(src, dst)
        return {"ok": True, "path": dst}
    except OSError as exc:
        return {"ok": False, "error": str(exc)}


def _parse_paths(arg) -> list[str]:
    if isinstance(arg, list):
        return arg
    return json.loads(arg) if arg else []


def op_trash(args: list[str]) -> dict:
    paths = _parse_paths(args[0]) if args else []
    if not paths:
        return {"ok": False, "error": "Nothing selected"}
    Gio, _ = get_gio()
    if Gio is not None:
        errors = []
        for p in paths:
            try:
                Gio.File.new_for_path(p).trash(None)
            except Exception as exc:
                errors.append(f"{os.path.basename(p)}: {exc}")
        return {"ok": len(errors) == 0, "count": len(paths) - len(errors), "error": "; ".join(errors)}
    try:
        res = subprocess.run(["gio", "trash", *paths], capture_output=True, text=True, timeout=30)
        if res.returncode != 0:
            return {"ok": False, "error": (res.stderr or "Trash failed").strip()}
        return {"ok": True, "count": len(paths)}
    except Exception as exc:
        return {"ok": False, "error": str(exc)}


def unique_dest(dest_dir: str, name: str) -> str:
    candidate = os.path.join(dest_dir, name)
    if not os.path.exists(candidate):
        return candidate
    stem = Path(name).stem
    suffix = Path(name).suffix
    idx = 1
    while True:
        tag = " (copy)" if idx == 1 else f" (copy {idx})"
        cand = os.path.join(dest_dir, f"{stem}{tag}{suffix}")
        if not os.path.exists(cand):
            return cand
        idx += 1


def op_restore(args: list[str]) -> dict:
    paths = _parse_paths(args[0]) if args else []
    if not paths:
        return {"ok": False, "error": "Nothing selected"}
    restored = 0
    errors = []
    home = os.path.expanduser("~")
    for p in paths:
        src = os.path.abspath(p)
        base = os.path.basename(src)
        info_file = os.path.join(TRASH_INFO_DIR, base + ".trashinfo")
        orig_path = ""
        if os.path.isfile(info_file):
            try:
                with open(info_file, "r", encoding="utf-8", errors="replace") as fh:
                    for line in fh:
                        if line.startswith("Path="):
                            raw = urllib.parse.unquote(line[5:].strip())
                            orig_path = raw if os.path.isabs(raw) else os.path.join(TRASH_DIR, raw)
                            break
            except OSError:
                pass
        if not orig_path:
            orig_path = os.path.join(home, base)
        try:
            dest_dir = os.path.dirname(orig_path)
            os.makedirs(dest_dir, exist_ok=True)
            dst = unique_dest(dest_dir, os.path.basename(orig_path))
            shutil.move(src, dst)
            if os.path.isfile(info_file):
                try:
                    os.unlink(info_file)
                except OSError:
                    pass
            restored += 1
        except Exception as exc:
            errors.append(f"{base}: {exc}")
    return {"ok": len(errors) == 0, "count": restored, "error": "; ".join(errors)}


def op_empty_trash(_args: list[str]) -> dict:
    try:
        res = subprocess.run(["gio", "trash", "--empty"], capture_output=True, text=True, timeout=30)
        if res.returncode != 0:
            for d in (TRASH_FILES_DIR, TRASH_INFO_DIR):
                if os.path.isdir(d):
                    for de in os.scandir(d):
                        if de.is_dir(follow_symlinks=False):
                            shutil.rmtree(de.path, ignore_errors=True)
                        else:
                            try:
                                os.unlink(de.path)
                            except OSError:
                                pass
        return {"ok": True}
    except Exception as exc:
        return {"ok": False, "error": str(exc)}


def op_delete(args: list[str]) -> dict:
    paths = _parse_paths(args[0]) if args else []
    if not paths:
        return {"ok": False, "error": "Nothing selected"}
    errors = []
    for p in paths:
        try:
            if is_gvfs_path(p):
                if os.path.isdir(p) and not os.path.islink(p):
                    for root, dirs, files in os.walk(p, topdown=False):
                        for fn in files:
                            subprocess.run(["gio", "remove", os.path.join(root, fn)], capture_output=True)
                        for dn in dirs:
                            subprocess.run(["gio", "remove", os.path.join(root, dn)], capture_output=True)
                    subprocess.run(["gio", "remove", p], capture_output=True)
                else:
                    res = subprocess.run(["gio", "remove", p], capture_output=True, text=True)
                    if res.returncode != 0:
                        errors.append(res.stderr.strip() or p)
            else:
                if os.path.isdir(p) and not os.path.islink(p):
                    shutil.rmtree(p)
                else:
                    os.unlink(p)
        except OSError as exc:
            errors.append(f"{os.path.basename(p)}: {exc}")
    return {"ok": len(errors) == 0, "errors": errors, "error": "; ".join(errors)}


def _gio_copy_file_progress(Gio, src: str, dst: str, item_idx: int, total_items: int, label: str) -> str:
    """Copy a single file via Gio.File.copy() emitting throttled byte-level progress JSON lines."""
    last_emit = [0.0]
    t0 = time.monotonic()

    def on_progress(cur_bytes, total_bytes, _user_data=None):
        now = time.monotonic()
        if now - last_emit[0] < 0.08 and cur_bytes < total_bytes:
            return
        last_emit[0] = now
        elapsed = max(0.05, now - t0)
        speed = human_size(int(cur_bytes / elapsed)) + "/s"
        pct = int((cur_bytes * 100) / total_bytes) if total_bytes > 0 else 0
        print(json.dumps({
            "progress": True,
            "done": item_idx,
            "total": total_items,
            "current": label,
            "pct": min(100, pct),
            "bytesStr": f"{human_size(cur_bytes)} / {human_size(total_bytes)}" if total_bytes > 0 else "",
            "speed": speed,
        }, ensure_ascii=False), flush=True)

    try:
        sf = Gio.File.new_for_path(src)
        df = Gio.File.new_for_path(dst)
        sf.copy(df, Gio.FileCopyFlags.OVERWRITE, None, on_progress, None)
        return ""
    except Exception as exc:
        return f"{os.path.basename(src)}: {exc}"


def _gio_copy_recursive(Gio, src: str, dst: str, item_idx: int, total_items: int) -> str:
    if os.path.isdir(src) and not os.path.islink(src):
        if is_gvfs_path(dst):
            subprocess.run(["gio", "mkdir", "-p", dst], capture_output=True)
        else:
            os.makedirs(dst, exist_ok=True)
        for root, dirs, files in os.walk(src):
            rel = os.path.relpath(root, src)
            cur_dst = dst if rel == "." else os.path.join(dst, rel)
            for dn in dirs:
                sub = os.path.join(cur_dst, dn)
                if is_gvfs_path(sub):
                    subprocess.run(["gio", "mkdir", "-p", sub], capture_output=True)
                else:
                    os.makedirs(sub, exist_ok=True)
            for fn in files:
                sfile = os.path.join(root, fn)
                dfile = os.path.join(cur_dst, fn)
                err = _gio_copy_file_progress(Gio, sfile, dfile, item_idx, total_items, fn)
                if err:
                    return err
        return ""
    return _gio_copy_file_progress(Gio, src, dst, item_idx, total_items, os.path.basename(src))


def cmd_paste(args: list[str]) -> None:
    if len(args) < 3:
        print(json.dumps({"done_all": True, "ok": False, "error": "Missing paste arguments"}), flush=True)
        return
    op = args[0]
    dest_dir = os.path.abspath(args[1])
    paths = _parse_paths(args[2])
    if not paths or not os.path.isdir(dest_dir):
        print(json.dumps({"done_all": True, "ok": False, "error": "Invalid source or destination"}), flush=True)
        return

    Gio, _ = get_gio()
    total = len(paths)
    errors = []
    transferred = 0

    for idx, src in enumerate(paths):
        src_abs = os.path.abspath(src)
        base = os.path.basename(src_abs)
        print(json.dumps({
            "progress": True,
            "done": idx,
            "total": total,
            "current": base,
            "pct": int((idx * 100) / max(1, total)),
            "bytesStr": "",
            "speed": "",
        }, ensure_ascii=False), flush=True)

        if not os.path.exists(src_abs):
            errors.append(f"{base}: not found")
            continue

        if os.path.isdir(src_abs) and (dest_dir == src_abs or dest_dir.startswith(src_abs + "/")):
            errors.append(f"{base}: cannot transfer into itself")
            continue

        if op == "cut" and os.path.dirname(src_abs) == dest_dir:
            transferred += 1
            continue

        dst = unique_dest(dest_dir, base) if op == "copy" else os.path.join(dest_dir, base)
        if op == "cut" and os.path.exists(dst):
            dst = unique_dest(dest_dir, base)

        use_gio = is_gvfs_path(src_abs) or is_gvfs_path(dst)
        same_dev = False
        if not use_gio:
            try:
                same_dev = os.stat(src_abs).st_dev == os.stat(dest_dir).st_dev
            except OSError:
                same_dev = False

        try:
            if op == "cut" and same_dev and not use_gio:
                os.rename(src_abs, dst)
            elif Gio is not None and (use_gio or op == "copy" or not same_dev):
                err = _gio_copy_recursive(Gio, src_abs, dst, idx, total)
                if err:
                    errors.append(err)
                    continue
                if op == "cut":
                    if is_gvfs_path(src_abs):
                        subprocess.run(["gio", "remove", src_abs], capture_output=True)
                    elif os.path.isdir(src_abs) and not os.path.islink(src_abs):
                        shutil.rmtree(src_abs)
                    else:
                        os.unlink(src_abs)
            else:
                if op == "copy":
                    if os.path.isdir(src_abs) and not os.path.islink(src_abs):
                        shutil.copytree(src_abs, dst, symlinks=True)
                    else:
                        shutil.copy2(src_abs, dst)
                else:
                    shutil.move(src_abs, dst)
            transferred += 1
        except Exception as exc:
            errors.append(f"{base}: {exc}")

    print(json.dumps({
        "done_all": True,
        "ok": len(errors) == 0,
        "count": transferred,
        "errors": errors,
        "error": "; ".join(errors),
    }, ensure_ascii=False), flush=True)


def op_open(args: list[str]) -> dict:
    if args:
        subprocess.Popen(
            ["xdg-open", args[0]],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    return {"ok": True}


def op_terminal(args: list[str]) -> dict:
    target = args[0] if args and os.path.isdir(args[0]) else os.path.expanduser("~")
    subprocess.Popen(
        ["kitty", "--single-instance", "--directory", target],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    return {"ok": True}


def op_copy_uri(args: list[str]) -> dict:
    paths = _parse_paths(args[0]) if args else []
    if paths:
        uri_list = "\r\n".join(path_to_uri(p) for p in paths) + "\r\n"
        try:
            subprocess.run(["wl-copy", "-t", "text/uri-list"], input=uri_list.encode("utf-8"), timeout=3)
        except Exception:
            pass
    return {"ok": True}


def op_copy_path(args: list[str]) -> dict:
    paths = _parse_paths(args[0]) if args else []
    if paths:
        try:
            subprocess.run(["wl-copy"], input="\n".join(paths).encode("utf-8"), timeout=3)
        except Exception:
            pass
    return {"ok": True}


def op_bookmark(args: list[str]) -> dict:
    if len(args) < 2:
        return {"bookmarks": load_bookmarks()}
    action, path = args[0], os.path.abspath(args[1])
    cur = [b["path"] for b in load_bookmarks()]
    if action == "add" and os.path.isdir(path) and path not in cur:
        cur.append(path)
        save_bookmarks(cur)
    elif action == "remove" and path in cur:
        cur.remove(path)
        save_bookmarks(cur)
    return {"bookmarks": load_bookmarks()}


def op_search(args: list[str]) -> dict:
    if len(args) < 2:
        return {"entries": []}
    root_dir = os.path.abspath(args[0])
    query = args[1].strip()
    show_hidden = (str(args[2]) == "1") if len(args) > 2 else False
    if not query or not os.path.isdir(root_dir):
        return {"entries": []}

    paths = []
    if shutil.which("fd") and not is_gvfs_path(root_dir):
        cmd = ["fd", "--max-results", "180", "--ignore-case"]
        if show_hidden:
            cmd.append("--hidden")
        cmd.extend([query, root_dir])
        try:
            res = subprocess.run(cmd, capture_output=True, text=True, timeout=6)
            paths = [line.strip() for line in res.stdout.splitlines() if line.strip()]
        except Exception:
            paths = []
    else:
        ql = query.lower()
        for r, dirs, files in os.walk(root_dir):
            if not show_hidden:
                dirs[:] = [d for d in dirs if not d.startswith(".")]
            for dn in dirs:
                if ql in dn.lower():
                    paths.append(os.path.join(r, dn))
                    if len(paths) >= 180:
                        break
            for fn in files:
                if not show_hidden and fn.startswith("."):
                    continue
                if ql in fn.lower():
                    paths.append(os.path.join(r, fn))
                    if len(paths) >= 180:
                        break
            if len(paths) >= 180:
                break

    entries = []
    for p in paths:
        try:
            is_link = os.path.islink(p)
            is_dir = os.path.isdir(p)
            st = os.stat(p)
            rel = os.path.relpath(p, root_dir)
            entries.append(build_entry(rel, p, is_dir, is_link, 0 if is_dir else st.st_size, st.st_mtime))
        except OSError:
            continue
    return {"entries": entries}


def op_preview(args: list[str]) -> dict:
    if not args:
        return {"ok": False}
    path = args[0]
    try:
        st = os.stat(path)
        if not os.path.isfile(path) or st.st_size > 2 * 1024 * 1024:
            return {"ok": False}
        with open(path, "rb") as fh:
            raw = fh.read(3072)
        if b"\x00" in raw:
            return {"ok": False}
        text = raw.decode("utf-8", errors="replace")
        lines = text.splitlines()[:28]
        return {"ok": True, "text": "\n".join(lines)}
    except OSError:
        return {"ok": False}


def op_respond(args: list[str]) -> dict:
    if len(args) < 3:
        return {"ok": False}
    req_id = args[0]
    status = int(args[1])
    paths = _parse_paths(args[2])
    filter_idx = int(args[3]) if len(args) > 3 and str(args[3]) != "" else -1

    payload = json.dumps({
        "id": req_id,
        "status": status,
        "paths": paths,
        "filter_idx": filter_idx,
    }, ensure_ascii=False).encode("utf-8")

    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(2.0)
            s.connect(SOCK_PATH)
            s.sendall(payload)
        return {"ok": True}
    except OSError as exc:
        print(f"socket error: {exc}", file=sys.stderr)
        return {"ok": False, "error": str(exc)}


OPS = {
    "list": op_list,
    "places": op_places,
    "mount": op_mount,
    "unmount": op_unmount,
    "mkdir": op_mkdir,
    "touch": op_touch,
    "rename": op_rename,
    "trash": op_trash,
    "restore": op_restore,
    "empty_trash": op_empty_trash,
    "delete": op_delete,
    "open": op_open,
    "terminal": op_terminal,
    "copy_uri": op_copy_uri,
    "copy_path": op_copy_path,
    "bookmark": op_bookmark,
    "search": op_search,
    "preview": op_preview,
    "respond": op_respond,
}


def cmd_worker() -> None:
    """Persistent JSON-lines stdin/stdout worker (~1ms per request, 0 spawn overhead)."""
    # Warm up Gio VolumeMonitor once at worker launch
    get_gio()
    for raw_line in sys.stdin:
        line = raw_line.strip()
        if not line:
            continue
        rid = None
        cmd = ""
        try:
            req = json.loads(line)
            rid = req.get("rid")
            cmd = str(req.get("cmd", ""))
            args = req.get("args") or []
            fn = OPS.get(cmd)
            if fn is None:
                res = {"ok": False, "error": f"Unknown cmd: {cmd}"}
            else:
                res = fn(args)
        except Exception as exc:
            res = {"ok": False, "error": str(exc)}
        print(json.dumps({"rid": rid, "cmd": cmd, "data": res}, ensure_ascii=False), flush=True)


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit(1)
    cmd = sys.argv[1]
    rest = sys.argv[2:]
    if cmd == "worker":
        cmd_worker()
    elif cmd == "paste":
        cmd_paste(rest)
    elif cmd in OPS:
        out = OPS[cmd](rest)
        if out is not None and cmd not in ("open", "terminal", "copy_uri", "copy_path", "respond"):
            print(json.dumps(out, ensure_ascii=False))
    else:
        sys.exit(1)


if __name__ == "__main__":
    main()
