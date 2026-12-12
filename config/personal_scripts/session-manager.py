#!/usr/bin/env python3
"""
Hyprland + Kitty + Vim Session Manager
Captures and restores workspaces, GUI apps, Kitty tabs/splits/scrollback,
allowlisted TUI viewers (glow, less, yazi, btop, etc.), and Vim :mksession state.
"""

from __future__ import annotations

import argparse
import glob
import gzip
import hashlib
import json
import os
import re
import shlex
import shutil
import socket
import subprocess
import sys
import threading
import time
from datetime import datetime
from pathlib import Path
from typing import Any

STATE_DIR = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "session-manager"
SNAPSHOTS_DIR = STATE_DIR / "snapshots"
LIVE_VIM_DIR = STATE_DIR / "live-vim"

MAX_SCROLLBACK_LINES = 1000
MAX_AUTOSAVES = 5
MAX_SHUTDOWN_SAVES = 5
MAX_KITTY_WS_RULE = 15

SHELL_NAMES = {"zsh", "bash", "sh", "fish", "dash", "nu", "tcsh", "csh", "ksh"}
VIM_NAMES = {"vim", "vi", "nvim", "view", "vimdiff"}

# Safe interactive/viewer processes to relaunch directly inside their pane.
# Destructive commands (rm, mv, dd, git push, yay, etc.) are intentionally excluded.
SAFE_RELAUNCH_BINS = {
    "vim", "vi", "nvim", "view", "vimdiff",
    "glow", "less", "most", "man", "bat", "info",
    "yazi", "ranger", "lf", "nnn", "mc",
    "btop", "htop", "top", "nvtop", "iotop", "glances",
    "cliamp", "aerc", "neomutt", "weechat", "lazygit", "tig", "ncdu", "cava",
    "ssh", "mosh", "dmesg", "journalctl", "tail", "watch",
    "gdb", "cgdb", "gdb-multiarch", "lldb",
    "python", "python3", "ipython", "bpython",
    "minicom", "picocom", "tio", "kitty-serial",
    "bluetui", "nmtui",
}

# Hyprland window classes to skip capturing
IGNORED_CLASS_PATTERNS = [
    re.compile(r"^quickshell", re.I),
    re.compile(r"^wlogout$", re.I),
    re.compile(r"^cliamp-scratchpad$", re.I),
    re.compile(r"^floating-kitty$", re.I),
    re.compile(r"^hyprland-share-picker$", re.I),
    re.compile(r"^xdg-desktop-portal", re.I),
    re.compile(r"^org\.freedesktop\.impl\.portal", re.I),
    re.compile(r"^com\.gabm\.satty$", re.I),
    re.compile(r"^hyprpolkitagent$", re.I),
]

# Clean launch command overrides for GUI apps whose /proc/<pid>/cmdline is noisy
GUI_CLASS_MAP: dict[str, list[str]] = {
    "zen": ["zen-browser"],
    "zen-alpha": ["zen-browser"],
    "zen-browser": ["zen-browser"],
    "firefox": ["firefox"],
    "librewolf": ["librewolf"],
    "brave-browser": ["brave"],
    "chromium": ["chromium"],
    "google-chrome": ["google-chrome-stable"],
    "discord": ["discord"],
    "vesktop": ["vesktop"],
    "code": ["code"],
    "code-oss": ["code"],
    "antigravity": ["antigravity"],
    "obsidian": ["obsidian"],
    "vlc": ["vlc"],
    "obs": ["obs"],
    "com.obsproject.studio": ["obs"],
    "qbittorrent": ["qbittorrent"],
    "org.qbittorrent.qbittorrent": ["qbittorrent"],
    "thunar": ["thunar"],
    "org.kde.dolphin": ["dolphin"],
    "sioyek": ["sioyek"],
    "mpv": ["mpv"],
    "blender": ["blender"],
    "ghidra": ["ghidra"],
    "org.pulseaudio.pavucontrol": ["pavucontrol"],
}

# GUI apps that preserve/share a single instance (skip spawning duplicates if already open)
SINGLETON_CLASSES = {
    "zen", "zen-alpha", "zen-browser", "firefox", "librewolf",
    "brave-browser", "chromium", "google-chrome",
    "discord", "vesktop", "code", "code-oss", "antigravity",
    "obsidian", "obs", "com.obsproject.studio",
    "qbittorrent", "org.qbittorrent.qbittorrent",
}

# Apps where preserving file/path positional arguments from /proc/<pid>/cmdline is useful
PRESERVE_ARGS_CLASSES = {"sioyek", "mpv", "vlc", "org.kde.dolphin", "thunar", "okular"}


def ensure_dirs() -> None:
    SNAPSHOTS_DIR.mkdir(parents=True, exist_ok=True)
    LIVE_VIM_DIR.mkdir(parents=True, exist_ok=True)


def run_cmd(cmd: list[str], timeout: float = 5.0) -> tuple[int, str, str]:
    try:
        p = subprocess.run(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=timeout,
        )
        return p.returncode, p.stdout, p.stderr
    except Exception as e:
        return 1, "", str(e)


def notify(title: str, body: str, urgency: str = "normal") -> None:
    if shutil.which("notify-send"):
        subprocess.Popen(
            ["notify-send", "-a", "Session Manager", "-u", urgency, title, body],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )


def is_ignored_class(cls: str) -> bool:
    if not cls:
        return True
    return any(p.search(cls) for p in IGNORED_CLASS_PATTERNS)


def is_kitty_class(cls: str) -> bool:
    c = (cls or "").lower()
    return c == "kitty" or c.startswith("kitty-ws-")


def ensure_hypr_env() -> None:
    """Auto-discover HYPRLAND_INSTANCE_SIGNATURE if invoked from systemd/cron."""
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return
    rt = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    hypr_dir = Path(rt) / "hypr"
    if not hypr_dir.is_dir():
        return
    # Pick the newest instance directory containing a live .socket.sock
    candidates = sorted(
        (d for d in hypr_dir.iterdir() if d.is_dir() and (d / ".socket.sock").exists()),
        key=lambda p: p.stat().st_mtime,
        reverse=True,
    )
    if candidates:
        os.environ["HYPRLAND_INSTANCE_SIGNATURE"] = candidates[0].name


def safe_ws_key(client: dict[str, Any]) -> int | str | None:
    """Return int workspace ID (>=1) for normal workspaces, 'scratchpad' for special:scratchpad, or None."""
    ws = client.get("workspace")
    if not isinstance(ws, dict):
        return None
    wname = (ws.get("name") or "").strip()
    if wname == "special:scratchpad":
        return "scratchpad"
    if ws.get("type") == "special" or wname.startswith("special:"):
        return None
    val = ws.get("id")
    if isinstance(val, int) and val >= 1:
        return val
    if isinstance(val, str) and val.isdigit() and int(val) >= 1:
        return int(val)
    return None


def ws_sort_key(wid: int | str) -> tuple[int, int]:
    if isinstance(wid, int):
        return (0, wid)
    if str(wid).isdigit():
        return (0, int(wid))
    return (1, 0)


def parse_ws_filter(raw: str) -> set[int | str] | None:
    if not raw:
        return None
    out: set[int | str] = set()
    for tok in raw.split(","):
        t = tok.strip().lower()
        if not t:
            continue
        if t in ("scratchpad", "special:scratchpad", "sp"):
            out.add("scratchpad")
        elif t.isdigit():
            out.add(int(t))
    return out or None


# Class alias groups for matching newly opened GUI windows to their saved class
CLASS_ALIAS_GROUPS = [
    {"zen", "zen-alpha", "zen-browser"},
    {"code", "code-oss"},
    {"discord", "vesktop"},
    {"obs", "com.obsproject.studio"},
    {"qbittorrent", "org.qbittorrent.qbittorrent"},
]

# Apps that spawn an updater/splash window before their real main window
SPLASH_APPS = {"discord", "vesktop"}


def classes_match(expected: str, actual: str) -> bool:
    e = (expected or "").lower()
    a = (actual or "").lower()
    if not e or not a:
        return False
    if e == a:
        return True
    for grp in CLASS_ALIAS_GROUPS:
        if e in grp and a in grp:
            return True
    return False


def hypr_move_window_silent(address: str, target_ws: int | str) -> bool:
    """Move a specific window address silently to target_ws without following focus."""
    ensure_hypr_env()
    addr = address if address.startswith("0x") else f"0x{address}"
    ws_lua = "'special:scratchpad'" if target_ws == "scratchpad" else str(int(target_ws))
    lua_expr = ""
    # A freshly opened window lands on the focused workspace, and with group:auto_group it
    # joins whatever group is focused there. Moving a grouped window drags the WHOLE group
    # along, so pull it out of the group first or we relocate the user's existing windows.
    client = next((c for c in get_hypr_clients() if c.get("address") == addr), None)
    if client and len(client.get("grouped") or []) > 1:
        lua_expr += f"hl.dispatch(hl.dsp.window.move({{ out_of_group = true, window = 'address:{addr}' }})); "
    lua_expr += f"hl.dispatch(hl.dsp.window.move({{ workspace = {ws_lua}, window = 'address:{addr}', follow = false }}))"
    rc, out, _ = run_cmd(["hyprctl", "eval", lua_expr], timeout=2.0)
    return rc == 0 and "error:" not in out.lower()


def hypr_close_window(address: str) -> bool:
    """Ask a window to close gracefully (same as SUPER+Q: apps may still prompt, e.g. kitty with vim)."""
    ensure_hypr_env()
    addr = address if address.startswith("0x") else f"0x{address}"
    rc, out, _ = run_cmd(["hyprctl", "eval", f"hl.dispatch(hl.dsp.window.close('address:{addr}'))"], timeout=2.0)
    return rc == 0 and "error:" not in out.lower()


def switch_close_candidates(clients: list[dict[str, Any]], include_scratchpad: bool) -> list[dict[str, Any]]:
    """Windows a project switch should close: everything on normal workspaces (plus
    special:scratchpad when the snapshot brings its own) except ignored utility classes.
    Other special workspaces (music, ...) are never touched."""
    out = []
    for c in clients:
        ws = safe_ws_key(c)
        if not (isinstance(ws, int) or (include_scratchpad and ws == "scratchpad")):
            continue
        if is_ignored_class(c.get("class") or ""):
            continue
        out.append(c)
    return out


def _short_path(p: str) -> str:
    home = str(Path.home())
    p = p or ""
    p = "~" + p[len(home):] if p.startswith(home) else p
    parts = [x for x in p.split("/") if x]
    return p if len(parts) <= 2 else "…/" + "/".join(parts[-2:])


def close_for_switch(clients: list[dict[str, Any]]) -> dict[str, Any]:
    """Close the current session for a project switch WITHOUT blocking on prompts.

    kitty windows are closed pane-by-pane over kitty IPC (no "are you sure?" dialog):
      * shell / relaunchable viewer (glow, htop, less file, ...) -> closed (the snapshot has it)
      * vim -> sent :qa; quits if everything is written, otherwise stays open (unsaved work)
      * anything else still running (builds, claude, ...) -> left open, never killed
    Other apps get a normal close request. Returns {"closed": n, "kept": [descriptions]}.
    """
    kept: list[str] = []
    closed = 0
    kitty_cs = [c for c in clients if is_kitty_class(c.get("class") or "")]
    other_cs = [c for c in clients if not is_kitty_class(c.get("class") or "")]
    want = {c.get("address") for c in kitty_cs}

    handled: set[str] = set()
    stays_open: set[str] = set()  # hypr windows that keep at least one pane
    vim_panes: list[tuple[str, int, str, str]] = []  # (sock, pane_id, label, hypr addr)
    matched = match_kitty_os_windows(kitty_cs) if kitty_cs else None
    if matched is not None:
        for sock, osw, hc in matched[0]:
            addr = hc.get("address") or ""
            if addr not in want:
                continue
            handled.add(addr)
            for tab in osw.get("tabs") or []:
                for pane in tab.get("windows") or []:
                    pid = pane.get("id")
                    fg = pick_foreground_process(pane)
                    fg_cmd = (fg or {}).get("cmdline") or []
                    b = base_binary_name(fg_cmd)
                    where = _short_path((fg or {}).get("cwd") or pane.get("cwd") or "")
                    if fg is None or (b not in VIM_NAMES and is_relaunchable(fg_cmd)):
                        run_cmd(["kitty", "@", "--to", f"unix:{sock}", "close-window", "--match", f"id:{pid}"], timeout=2.0)
                    elif b in VIM_NAMES:
                        # <Esc> out of insert/visual mode, then quit only if nothing is unsaved.
                        run_cmd(["kitty", "@", "--to", f"unix:{sock}", "send-text", "--match", f"id:{pid}", "\\x1b\\x1b:qa\\r"], timeout=2.0)
                        vim_panes.append((sock, pid, f"vim in {where}", addr))
                    else:
                        kept.append(f"{b or 'program'} in {where}")
                        stays_open.add(addr)

    # vim panes: if vim quit (pane is back at a shell) close the pane, else it has unsaved changes.
    if vim_panes:
        deadline = time.monotonic() + 2.0
        pending = list(vim_panes)
        while pending and time.monotonic() < deadline:
            time.sleep(0.25)
            still: list[tuple[str, int, str, str]] = []
            by_sock: dict[str, Any] = {}
            for sock, pid, label, addr in pending:
                if sock not in by_sock:
                    by_sock[sock] = kitty_ipc_json(sock, ["ls"]) or []
                pane = next((w for o in by_sock[sock] for t in o.get("tabs") or [] for w in t.get("windows") or []
                             if w.get("id") == pid), None)
                if pane is None:
                    continue
                fg = pick_foreground_process(pane)
                if fg is None or base_binary_name(fg.get("cmdline") or []) not in VIM_NAMES:
                    run_cmd(["kitty", "@", "--to", f"unix:{sock}", "close-window", "--match", f"id:{pid}"], timeout=2.0)
                else:
                    still.append((sock, pid, label, addr))
            pending = still
        kept.extend(f"{label} (unsaved changes)" for _s, _p, label, _a in pending)
        stays_open.update(a for _s, _p, _l, a in pending)

    # kitty windows IPC could not reach + every other app: ordinary close request.
    for c in [c for c in kitty_cs if c.get("address") not in handled] + other_cs:
        hypr_close_window(c.get("address") or "")
        time.sleep(0.03)

    # Brief settle so restored windows don't land next to ones that are mid-close.
    addrs = {c.get("address") for c in clients} - stays_open
    deadline = time.monotonic() + 3.0
    remaining = set(addrs)
    while remaining and time.monotonic() < deadline:
        time.sleep(0.2)
        remaining = addrs & {c.get("address") for c in get_hypr_clients()}
    closed = len(addrs - remaining)
    return {"closed": closed, "kept": kept}


def save_before_switch(target_name: str) -> str | None:
    """Snapshot the current session (separate process so its JSON doesn't mix with ours)."""
    stamp = datetime.now().strftime("%H:%M")
    rc, out, _ = run_cmd(
        [sys.executable, os.path.abspath(__file__), "save", "--kind", "manual",
         "--name", f"Before switch → {target_name} ({stamp})"],
        timeout=30.0,
    )
    if rc != 0:
        return None
    try:
        return json.loads(out.strip().splitlines()[-1]).get("id")
    except Exception:
        return None


def detach_from_terminal() -> None:
    """A switch may close the very kitty window this command was typed in. Survive that:
    ignore SIGHUP and stop writing to the (soon dead) tty."""
    import signal
    signal.signal(signal.SIGHUP, signal.SIG_IGN)
    if sys.stdout.isatty() or sys.stderr.isatty():
        print("Switching session… (output detached; you'll get a notification)", flush=True)
        devnull = os.open(os.devnull, os.O_WRONLY)
        os.dup2(devnull, 1)
        os.dup2(devnull, 2)


class OpenWindowRecorder(threading.Thread):
    """Records every openwindow event (address, class, workspace) in order on its own socket2
    connection, so restored windows can be matched back to their snapshot entries."""

    def __init__(self) -> None:
        super().__init__(daemon=True)
        self.events: list[tuple[str, str, str]] = []
        self._stop_evt = threading.Event()
        self._sock = connect_hypr_socket2()

    def run(self) -> None:
        if self._sock is None:
            return
        buf = ""
        while not self._stop_evt.is_set():
            try:
                chunk = self._sock.recv(4096)
            except socket.timeout:
                continue
            except Exception:
                break
            if not chunk:
                break
            buf += chunk.decode("utf-8", errors="replace")
            while "\n" in buf:
                line, buf = buf.split("\n", 1)
                if line.startswith("openwindow>>"):
                    parts = line[len("openwindow>>"):].split(",", 3)
                    if len(parts) >= 3:
                        addr = parts[0].strip()
                        addr = addr if addr.startswith("0x") else f"0x{addr}"
                        self.events.append((addr, parts[2].strip(), parts[1].strip()))

    def stop(self) -> None:
        self._stop_evt.set()
        if self._sock is not None:
            try:
                self._sock.close()
            except Exception:
                pass


def _hypr_eval(expr: str) -> None:
    run_cmd(["hyprctl", "eval", expr], timeout=2.0)


def _client_by_addr(addr: str) -> dict[str, Any] | None:
    return next((c for c in get_hypr_clients() if c.get("address") == addr), None)


def _hypr_json(*args: str) -> Any:
    rc, out, _ = run_cmd(["hyprctl", *args, "-j"])
    try:
        return json.loads(out) if rc == 0 and out.strip() else None
    except json.JSONDecodeError:
        return None


def refocus_under_cursor(workspace_id: int | None = None) -> None:
    """Give keyboard focus to the window under the mouse (optionally after returning to
    workspace_id). With follow_mouse=1 focus only tracks the mouse when it *moves*, so after
    windows are closed/opened/grouped programmatically the keyboard can be left on a window
    on another (hidden) workspace while the cursor sits over the one you're looking at."""
    ensure_hypr_env()
    if isinstance(workspace_id, int):
        _hypr_eval(f"hl.dispatch(hl.dsp.focus({{ workspace = {workspace_id} }}))")
    pos = _hypr_json("cursorpos") or {}
    x, y = pos.get("x"), pos.get("y")
    monitors = _hypr_json("monitors") or []
    visible_ws: set[int] = set()
    for m in monitors:
        for key in ("activeWorkspace", "specialWorkspace"):
            wid = (m.get(key) or {}).get("id")
            if isinstance(wid, int) and wid != 0:
                visible_ws.add(wid)
    target = None
    if isinstance(x, (int, float)) and isinstance(y, (int, float)):
        hits = []
        for c in get_hypr_clients():
            if (c.get("workspace") or {}).get("id") not in visible_ws or c.get("hidden"):
                continue
            (cx, cy), (cw, ch) = c.get("at") or (0, 0), c.get("size") or (0, 0)
            if cx <= x < cx + cw and cy <= y < cy + ch:
                hits.append(c)
        # Floating/pinned windows sit on top of tiled ones.
        hits.sort(key=lambda c: (not c.get("floating"), not c.get("pinned")))
        target = hits[0] if hits else None
    if target is not None:
        _hypr_eval(f"hl.dispatch(hl.dsp.focus({{ window = 'address:{target.get('address')}' }}))")


def rebuild_hypr_groups(groups: list[list[str]]) -> int:
    """Re-create Hyprland tabbed groups from ordered address lists.
    Hyprland only joins groups by direction relative to what is on screen, so each group's
    workspace is briefly focused (animations off), then focus returns to where it was."""
    groups = [g for g in groups if len(g) >= 2]
    if not groups:
        return 0
    ensure_hypr_env()
    rc, out, _ = run_cmd(["hyprctl", "activewindow", "-j"])
    try:
        orig_focus = json.loads(out).get("address") if rc == 0 and out.strip() else None
    except json.JSONDecodeError:
        orig_focus = None
    rc, out, _ = run_cmd(["hyprctl", "activeworkspace", "-j"])
    try:
        orig_ws = json.loads(out).get("id") if rc == 0 else None
    except json.JSONDecodeError:
        orig_ws = None
    rc, out, _ = run_cmd(["hyprctl", "getoption", "animations:enabled", "-j"])
    try:
        anim_was_on = bool(json.loads(out).get("bool", True)) if rc == 0 else True
    except json.JSONDecodeError:
        anim_was_on = True

    built = 0
    _hypr_eval("hl.config({ animations = { enabled = false } })")
    try:
        for members in groups:
            lead = members[0]
            lc = _client_by_addr(lead)
            if lc is None:
                continue
            _hypr_eval(f"hl.dispatch(hl.dsp.focus({{ window = 'address:{lead}' }}))")
            if lc.get("grouped"):
                if set(lc["grouped"]) - set(members):
                    _hypr_eval(f"hl.dispatch(hl.dsp.window.move({{ out_of_group = true, window = 'address:{lead}' }}))")
                    _hypr_eval("hl.dispatch(hl.dsp.group.toggle())")
            else:
                _hypr_eval("hl.dispatch(hl.dsp.group.toggle())")
            joined = 1
            for addr in members[1:]:
                xc = _client_by_addr(addr)
                if xc is None or xc.get("workspace", {}).get("id") != lc.get("workspace", {}).get("id"):
                    continue
                if lead in (xc.get("grouped") or []):
                    joined += 1
                    continue
                if xc.get("grouped"):
                    _hypr_eval(f"hl.dispatch(hl.dsp.window.move({{ out_of_group = true, window = 'address:{addr}' }}))")
                _hypr_eval(f"hl.dispatch(hl.dsp.focus({{ window = 'address:{addr}' }}))")
                for d in "lurd":
                    _hypr_eval(f"hl.dispatch(hl.dsp.window.move({{ into_group = '{d}' }}))")
                    now = _client_by_addr(addr) or {}
                    if lead in (now.get("grouped") or []):
                        joined += 1
                        break
                    if now.get("grouped"):  # landed in a wrong neighbouring group: undo
                        _hypr_eval(f"hl.dispatch(hl.dsp.window.move({{ out_of_group = true, window = 'address:{addr}' }}))")
            if joined >= 2:
                built += 1
    finally:
        if isinstance(orig_ws, int):
            _hypr_eval(f"hl.dispatch(hl.dsp.focus({{ workspace = {orig_ws} }}))")
        elif orig_focus and _client_by_addr(orig_focus):
            _hypr_eval(f"hl.dispatch(hl.dsp.focus({{ window = 'address:{orig_focus}' }}))")
        _hypr_eval(f"hl.config({{ animations = {{ enabled = {'true' if anim_was_on else 'false'} }} }})")
        refocus_under_cursor()
        # With animations off, Hyprland applies the group layout instantly but doesn't always
        # damage the screen, so the change only shows up on the next cursor move. Force a frame.
        _hypr_eval("hl.dispatch(hl.dsp.force_renderer_reload())")
    return built


def connect_hypr_socket2() -> socket.socket | None:
    ensure_hypr_env()
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    if not sig:
        return None
    rt = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    sock_path = Path(rt) / "hypr" / sig / ".socket2.sock"
    if not sock_path.exists():
        return None
    try:
        s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        s.settimeout(0.5)
        s.connect(str(sock_path))
        return s
    except Exception:
        return None


def watch_and_place_windows(
    sock: socket.socket | None,
    pending: list[dict[str, Any]],
    pre_existing_addrs: set[str],
    timeout_sec: float = 20.0,
) -> None:
    """
    Listen on Hyprland's .socket2.sock for openwindow events and immediately move each
    newly spawned restored GUI app to its exact saved workspace regardless of cursor position.
    """
    if not pending:
        if sock:
            sock.close()
        return

    deadline = time.monotonic() + timeout_sec
    splash_grace_until = 0.0
    placed_addrs: set[str] = set()
    buf = ""

    def _try_place(raw_addr: str, cls: str, curr_ws: str) -> None:
        nonlocal splash_grace_until
        addr = raw_addr if raw_addr.startswith("0x") else f"0x{raw_addr}"
        if addr in pre_existing_addrs or addr in placed_addrs:
            return
        for item in pending:
            if item["done"] and not item["keep_alive"]:
                continue
            if classes_match(item["class"], cls):
                target_ws = item["target_ws"]
                want_ws_str = "special:scratchpad" if target_ws == "scratchpad" else str(target_ws)
                if curr_ws != want_ws_str:
                    hypr_move_window_silent(addr, target_ws)
                placed_addrs.add(addr)
                if not item["done"]:
                    item["done"] = True
                    if item["keep_alive"]:
                        # Allow extra seconds for Discord/Electron updater -> main window handoff
                        splash_grace_until = max(splash_grace_until, time.monotonic() + 10.0)
                break

    try:
        while time.monotonic() < deadline:
            all_done = all(item["done"] for item in pending)
            if all_done and time.monotonic() >= splash_grace_until:
                break

            if sock is not None:
                try:
                    chunk = sock.recv(4096)
                    if not chunk:
                        break
                    buf += chunk.decode("utf-8", errors="replace")
                    while "\n" in buf:
                        line, buf = buf.split("\n", 1)
                        if line.startswith("openwindow>>"):
                            payload = line[len("openwindow>>"):]
                            parts = payload.split(",", 3)
                            if len(parts) >= 3:
                                _try_place(parts[0].strip(), parts[2].strip(), parts[1].strip())
                except socket.timeout:
                    continue
                except Exception:
                    break
            else:
                # Polling fallback if socket2 is unavailable
                for c in get_hypr_clients():
                    addr = c.get("address") or ""
                    cls = c.get("class") or ""
                    ws = safe_ws_key(c)
                    curr = "special:scratchpad" if ws == "scratchpad" else str(ws or "")
                    _try_place(addr, cls, curr)
                time.sleep(0.25)
    finally:
        if sock is not None:
            try:
                sock.close()
            except Exception:
                pass


def hypr_exec_on_workspace(target_ws: int | str, cmd_str: str) -> bool:
    """Launch a command on target_ws silently, supporting Hyprland 0.57+ Lua eval."""
    ensure_hypr_env()
    ws_spec = "special:scratchpad" if target_ws == "scratchpad" else str(target_ws)
    spec = f"[workspace {ws_spec} silent] {cmd_str}"
    lua_expr = f"hl.dispatch(hl.dsp.exec_cmd({json.dumps(spec, ensure_ascii=False)}))"
    rc, out, _ = run_cmd(["hyprctl", "eval", lua_expr], timeout=3.0)
    if rc == 0 and "error:" not in out.lower():
        return True
    rc2, _, _ = run_cmd(["hyprctl", "dispatch", "exec", spec], timeout=3.0)
    return rc2 == 0


def get_hypr_clients() -> list[dict[str, Any]]:
    ensure_hypr_env()
    rc, out, _ = run_cmd(["hyprctl", "clients", "-j"])
    if rc != 0 or not out.strip():
        return []
    try:
        data = json.loads(out)
        return data if isinstance(data, list) else []
    except json.JSONDecodeError:
        return []


def get_hypr_workspaces() -> list[dict[str, Any]]:
    ensure_hypr_env()
    rc, out, _ = run_cmd(["hyprctl", "workspaces", "-j"])
    if rc != 0 or not out.strip():
        return []
    try:
        data = json.loads(out)
        return data if isinstance(data, list) else []
    except json.JSONDecodeError:
        return []


def read_proc_cmdline(pid: int) -> list[str]:
    try:
        raw = Path(f"/proc/{pid}/cmdline").read_bytes()
        if not raw:
            return []
        parts = [p.decode("utf-8", errors="replace") for p in raw.split(b"\x00") if p]
        return parts
    except Exception:
        return []


def read_proc_cwd(pid: int) -> str:
    try:
        return os.readlink(f"/proc/{pid}/cwd")
    except Exception:
        return str(Path.home())


def get_proc_children(pid: int) -> list[int]:
    children: list[int] = []
    task_dir = Path(f"/proc/{pid}/task")
    if not task_dir.is_dir():
        return children
    for t in task_dir.iterdir():
        ch_file = t / "children"
        try:
            txt = ch_file.read_text().strip()
            if txt:
                for tok in txt.split():
                    if tok.isdigit():
                        children.append(int(tok))
        except Exception:
            continue
    return children


def get_deepest_foreground_proc(shell_pid: int) -> tuple[int, list[str], str]:
    """Find the command running in a shell: walk down through nested shells only, and stop at
    the first real program (so `glow -p x.md` is reported, not the `less` pager it spawned)."""
    curr = shell_pid
    visited = {curr}
    while True:
        kids = [k for k in get_proc_children(curr) if k not in visited]
        if not kids:
            break
        nxt = max(kids)  # most recently spawned child
        visited.add(nxt)
        curr = nxt
        if base_binary_name(read_proc_cmdline(curr)) not in SHELL_NAMES:
            break
    return curr, read_proc_cmdline(curr), read_proc_cwd(curr)


def find_kitty_sockets() -> list[str]:
    candidates: set[str] = set()
    patterns = ["/tmp/kitty-ipc*"]
    xdg_rt = os.environ.get("XDG_RUNTIME_DIR")
    if xdg_rt:
        patterns.append(os.path.join(xdg_rt, "kitty-ipc*"))
    for pat in patterns:
        for path in glob.glob(pat):
            try:
                if os.path.exists(path):
                    candidates.add(path)
            except Exception:
                continue
    return sorted(candidates)


def kitty_ipc_json(sock: str, args: list[str], timeout: float = 3.0) -> Any:
    rc, out, _ = run_cmd(["kitty", "@", "--to", f"unix:{sock}"] + args, timeout=timeout)
    if rc != 0 or not out.strip():
        return None
    try:
        return json.loads(out)
    except json.JSONDecodeError:
        return None


def kitty_ipc_text(sock: str, args: list[str], timeout: float = 3.0) -> str:
    rc, out, _ = run_cmd(["kitty", "@", "--to", f"unix:{sock}"] + args, timeout=timeout)
    return out if rc == 0 else ""


def extract_vim_files_from_session(vim_session_path: Path) -> list[str]:
    files: list[str] = []
    seen: set[str] = set()
    try:
        for line in vim_session_path.read_text(errors="replace").splitlines():
            m = re.match(r"^(?:badd\s+\+\d+|edit|argadd)\s+(.+)$", line.strip())
            if m:
                raw = m.group(1).strip()
                # Unescape vim filename spaces
                fname = raw.replace(r"\ ", " ")
                if fname and not fname.startswith("[") and fname not in seen:
                    seen.add(fname)
                    files.append(fname)
    except Exception:
        pass
    return files


VIM_OPTS_WITH_ARG = {"-S", "-c", "--cmd", "-u", "-U", "-i", "-t", "-q", "-T", "-w", "-W", "-s", "-r", "--servername", "--remote"}


def extract_vim_files_from_cmdline(cmdline: list[str], cwd: str) -> list[str]:
    """Files named on a vim command line (skips options and their arguments, e.g. -S x)."""
    files: list[str] = []
    skip = False
    for arg in cmdline[1:]:
        if skip:
            skip = False
            continue
        if arg in VIM_OPTS_WITH_ARG:
            skip = True
            continue
        if arg == "--" or arg.startswith("-") or arg.startswith("+"):
            continue
        p = Path(arg)
        if not p.is_absolute():
            p = Path(cwd) / p
        if p.is_file() or not p.exists():
            files.append(str(p))
    return files


def vim_open_files(pid: int | None, cmdline: list[str], cwd: str) -> list[str]:
    """Files a running vim has open. vim keeps each buffer's swap file open, so
    /proc/<pid>/fd gives the real list (including files opened later with :e);
    the command line is only a fallback."""
    files: list[str] = []
    if pid:
        try:
            for fd in os.listdir(f"/proc/{pid}/fd"):
                try:
                    target = os.readlink(f"/proc/{pid}/fd/{fd}")
                except OSError:
                    continue
                m = re.match(r"^(.*)/(.+)\.sw[a-p]$", target)
                if not m:
                    continue
                d, name = m.group(1), m.group(2)
                if "%" in name:  # swap in a central dir: %home%me%file.c
                    real = name.replace("%", "/")
                else:
                    real = os.path.join(d, name[1:] if name.startswith(".") else name)
                if os.path.isfile(real) and real not in files:
                    files.append(real)
        except OSError:
            pass
    return files or extract_vim_files_from_cmdline(cmdline, cwd)


def trim_ansi_scrollback(text: str, max_lines: int = MAX_SCROLLBACK_LINES) -> str:
    lines = text.splitlines()
    # Strip trailing empty/whitespace lines
    while lines and not lines[-1].strip():
        lines.pop()
    if len(lines) > max_lines:
        lines = lines[-max_lines:]
    return ("\n".join(lines) + "\n") if lines else ""


def base_binary_name(cmdline: list[str]) -> str:
    if not cmdline:
        return ""
    b = os.path.basename(cmdline[0]).lstrip("-")
    return b


# Viewers that are useless when relaunched without an argument (e.g. `less` fed from a pipe
# by git/man, `tail`/`watch` with nothing to show).
NEEDS_ARG_BINS = {"less", "most", "bat", "tail", "watch", "man", "info"}


def is_relaunchable(cmdline: list[str]) -> bool:
    b = base_binary_name(cmdline)
    if b not in SAFE_RELAUNCH_BINS or any("session-manager.py" in a for a in cmdline):
        return False
    if b in NEEDS_ARG_BINS and not any(not a.startswith("-") for a in cmdline[1:]):
        return False
    return True


def proc_ppid(pid: int) -> int:
    try:
        stat = Path(f"/proc/{pid}/stat").read_text()
        return int(stat[stat.rindex(")") + 2:].split()[1])
    except Exception:
        return -1


def pick_foreground_process(pane: dict[str, Any]) -> dict[str, Any] | None:
    fg_list = pane.get("foreground_processes") or []
    non_shells = [
        p for p in fg_list
        if base_binary_name(p.get("cmdline") or []) not in SHELL_NAMES
    ]
    if not non_shells:
        return None
    # Return the command the user actually typed: the top of the foreground process tree,
    # not a helper it spawned (e.g. `glow -p x.md` runs `less` as its pager; vim may run
    # `make`). For a pipeline (`git log | less`) that is the first stage.
    fg_pids = {p.get("pid") for p in non_shells}
    roots = [p for p in non_shells if proc_ppid(p.get("pid") or 0) not in fg_pids]
    roots.sort(key=lambda p: p.get("pid") or 0)
    return (roots or non_shells)[0]


def match_kitty_os_windows(
    hypr_kitty_clients: list[dict[str, Any]],
) -> tuple[list[tuple[str, dict[str, Any], dict[str, Any]]], set[str]] | None:
    """Pair every kitty OS window (from `kitty @ ls` on each IPC socket) with its Hyprland
    client. Returns ([(socket, os_window, hypr_client)], matched_addresses), or None when no
    kitty IPC socket answers."""
    sockets = find_kitty_sockets()
    if not sockets:
        return None

    # Load ls output from each responsive socket
    sock_data: list[tuple[str, list[dict[str, Any]]]] = []
    for sock in sockets:
        ls_out = kitty_ipc_json(sock, ["ls"])
        if isinstance(ls_out, list) and ls_out:
            sock_data.append((sock, ls_out))

    if not sock_data:
        return None

    # Tag each OS window briefly so we can match Kitty OS windows to Hyprland clients even
    # under --single-instance (one PID for all windows; no platform_window_id on Wayland).
    # The OS window title follows the *active pane* title, not the tab title, so the tag
    # must go on that pane via set-window-title.
    tag_map: dict[str, tuple[str, dict[str, Any], int]] = {}
    tagged_panes: list[tuple[str, int, str]] = []  # (sock, pane_id, original_title)

    for s_idx, (sock, os_wins) in enumerate(sock_data):
        for osw in os_wins:
            tabs = osw.get("tabs") or []
            if not tabs:
                continue
            active_tab = next((t for t in tabs if t.get("is_active") or t.get("is_focused")), tabs[0])
            panes = active_tab.get("windows") or []
            if not panes:
                continue
            active_pane = next((w for w in panes if w.get("is_active") or w.get("is_focused")), panes[0])
            pane_id = active_pane.get("id")
            if pane_id is None:
                continue
            tag = f"__SM_TAG_{s_idx}_{osw.get('id')}__"
            rc, _, _ = run_cmd(
                ["kitty", "@", "--to", f"unix:{sock}", "set-window-title", "--temporary",
                 "--match", f"id:{pane_id}", tag],
                timeout=1.5,
            )
            if rc == 0:
                tag_map[tag] = (sock, osw, pane_id)
                tagged_panes.append((sock, pane_id, active_pane.get("title") or ""))

    # Wait until Hyprland reports every tag as a window title (usually ~60ms).
    refreshed_clients = hypr_kitty_clients
    if tagged_panes:
        deadline = time.monotonic() + 2.0
        while True:
            refreshed_clients = get_hypr_clients()
            seen = {c.get("title") for c in refreshed_clients}
            if all(t in seen for t in tag_map) or time.monotonic() > deadline:
                break
            time.sleep(0.03)

    # Put the original titles back (temporary, so programs can keep updating them).
    for sock, pane_id, orig_title in tagged_panes:
        run_cmd(
            ["kitty", "@", "--to", f"unix:{sock}", "set-window-title", "--temporary",
             "--match", f"id:{pane_id}", orig_title or " "],
            timeout=1.5,
        )

    # Map tag -> Hyprland client
    client_by_addr = {c.get("address", ""): c for c in hypr_kitty_clients}
    osw_to_client: dict[str, dict[str, Any]] = {}
    matched_addrs: set[str] = set()

    for rc_client in refreshed_clients:
        title = rc_client.get("title") or ""
        addr = rc_client.get("address") or ""
        if title in tag_map:
            orig_client = client_by_addr.get(addr, rc_client)
            osw_to_client[title] = orig_client
            if addr:
                matched_addrs.add(addr)

    pairs = [(tm[0], tm[1], osw_to_client[tag]) for tag, tm in tag_map.items() if tag in osw_to_client]
    return pairs, matched_addrs


def capture_kitty_via_ipc(
    hypr_kitty_clients: list[dict[str, Any]],
    snap_dir: Path,
    workspace_filter: set[int | str] | None,
) -> tuple[list[dict[str, Any]], set[str], bool]:
    """
    Query all live Kitty IPC sockets, match each OS window to its Hyprland client,
    and capture tabs, splits, foreground commands, Vim sessions, and ANSI scrollback.
    Returns (captured_kitty_windows, matched_hypr_addresses, ipc_was_used).
    """
    matched = match_kitty_os_windows(hypr_kitty_clients)
    if matched is None:
        return [], set(), False
    pairs, matched_addrs = matched

    scroll_dir = snap_dir / "scrollback"
    vim_dir = snap_dir / "vim"
    scroll_dir.mkdir(parents=True, exist_ok=True)
    vim_dir.mkdir(parents=True, exist_ok=True)

    captured: list[dict[str, Any]] = []
    pane_counter = 0

    for sock, osw, hclient in pairs:
        ws_id = safe_ws_key(hclient)
        if ws_id is None:
            continue
        if workspace_filter is not None and ws_id not in workspace_filter:
            continue

        tabs_captured: list[dict[str, Any]] = []
        vim_files_in_win: list[str] = []

        for tab in osw.get("tabs") or []:
            panes_captured: list[dict[str, Any]] = []
            for pane in tab.get("windows") or []:
                pane_counter += 1
                win_id = pane.get("id")
                cwd = pane.get("cwd") or str(Path.home())
                fg = pick_foreground_process(pane)

                pane_rec: dict[str, Any] = {
                    "cwd": cwd,
                    "title": pane.get("title") or "",
                    "is_focused": bool(pane.get("is_active") or pane.get("is_focused")),
                    "mode": "shell",
                    "cmdline": [],
                    "vim_session": None,
                    "vim_files": [],
                    "scrollback_file": None,
                }

                if fg:
                    fg_cmd = fg.get("cmdline") or []
                    fg_cwd = fg.get("cwd") or cwd
                    fg_pid = fg.get("pid")
                    fg_bin = base_binary_name(fg_cmd)
                    pane_rec["cwd"] = fg_cwd

                    if fg_bin in VIM_NAMES:
                        pane_rec["mode"] = "vim"
                        pane_rec["cmdline"] = fg_cmd
                        live_sess = LIVE_VIM_DIR / f"{fg_pid}.vim" if fg_pid else None
                        if live_sess and live_sess.is_file():
                            rel_sess = f"vim/pane_{pane_counter}.vim"
                            shutil.copy2(live_sess, snap_dir / rel_sess)
                            pane_rec["vim_session"] = rel_sess
                            vfiles = extract_vim_files_from_session(snap_dir / rel_sess)
                            pane_rec["vim_files"] = vfiles
                            pane_rec["cmdline"] = [fg_cmd[0] if fg_cmd else "vim"] + vfiles
                            vim_files_in_win.extend(vfiles)
                        else:
                            # No live session (vim started before the hook): reopen its files.
                            vfiles = vim_open_files(fg_pid, fg_cmd, fg_cwd)
                            pane_rec["cmdline"] = [fg_cmd[0] if fg_cmd else "vim"] + vfiles
                            pane_rec["vim_files"] = vfiles
                            vim_files_in_win.extend(vfiles)
                    elif is_relaunchable(fg_cmd):
                        pane_rec["mode"] = "command"
                        pane_rec["cmdline"] = fg_cmd
                    else:
                        # Non-allowlisted active command -> save scrollback instead of re-running
                        pane_rec["mode"] = "shell"

                if pane_rec["mode"] == "shell" and win_id is not None:
                    raw_text = kitty_ipc_text(
                        sock, ["get-text", "--match", f"id:{win_id}", "--extent=all", "--ansi"]
                    )
                    trimmed = trim_ansi_scrollback(raw_text)
                    if trimmed:
                        rel_scroll = f"scrollback/pane_{pane_counter}.ansi.gz"
                        with gzip.open(snap_dir / rel_scroll, "wt", encoding="utf-8", compresslevel=5) as gz:
                            gz.write(trimmed)
                        pane_rec["scrollback_file"] = rel_scroll

                panes_captured.append(pane_rec)

            tabs_captured.append({
                "title": tab.get("title") or "",
                "layout": tab.get("layout") or "splits",
                "layout_state": tab.get("layout_state") or None,
                "groups": tab.get("groups") or [],
                "is_focused": bool(tab.get("is_active") or tab.get("is_focused")),
                "panes": panes_captured,
            })

        captured.append({
            "type": "kitty",
            "workspace": ws_id,
            "class": hclient.get("class") or "kitty",
            "title": hclient.get("title") or "",
            "floating": bool(hclient.get("floating")),
            "_addr": hclient.get("address") or "",
            "ipc_captured": True,
            "tabs": tabs_captured,
            "vim_files": sorted(set(vim_files_in_win)),
        })

    return captured, matched_addrs, True


def capture_kitty_fallback(
    unmatched_clients: list[dict[str, Any]],
    snap_dir: Path,
    workspace_filter: set[int | str] | None,
) -> list[dict[str, Any]]:
    """
    Fallback for Kitty windows running without listen_on/allow_remote_control
    (e.g. windows already open before enabling Kitty IPC).
    Inspects /proc child shells of each Kitty PID to preserve cwds and Vim/CLI commands.
    """
    if not unmatched_clients:
        return []

    vim_dir = snap_dir / "vim"
    vim_dir.mkdir(parents=True, exist_ok=True)

    # Group clients by Kitty PID (under --single-instance, all share one PID)
    by_pid: dict[int, list[dict[str, Any]]] = {}
    for c in unmatched_clients:
        ws_id = safe_ws_key(c)
        if ws_id is None:
            continue
        if workspace_filter is not None and ws_id not in workspace_filter:
            continue
        pid = int(c.get("pid") or 0)
        by_pid.setdefault(pid, []).append(c)

    captured: list[dict[str, Any]] = []
    pane_counter = 1000

    for kitty_pid, clients in by_pid.items():
        # Collect child shell processes of this Kitty master process
        shell_infos: list[dict[str, Any]] = []
        for child_pid in get_proc_children(kitty_pid):
            cmd = read_proc_cmdline(child_pid)
            if not cmd:
                continue
            fg_pid, fg_cmd, fg_cwd = get_deepest_foreground_proc(child_pid)
            shell_cwd = read_proc_cwd(child_pid)
            shell_infos.append({
                "shell_pid": child_pid,
                "shell_cwd": shell_cwd,
                "fg_pid": fg_pid,
                "fg_cmd": fg_cmd,
                "fg_cwd": fg_cwd or shell_cwd,
                "used": False,
            })

        def _make_pane(info: dict[str, Any], title_hint: str, focused: bool) -> tuple[dict[str, Any], list[str]]:
            nonlocal pane_counter
            pane_counter += 1
            pane_rec: dict[str, Any] = {
                "cwd": info["fg_cwd"] if info else str(Path.home()),
                "title": title_hint,
                "is_focused": focused,
                "mode": "shell",
                "cmdline": [],
                "vim_session": None,
                "vim_files": [],
                "scrollback_file": None,
            }
            vfiles_out: list[str] = []
            if info is not None:
                fg_cmd = info["fg_cmd"]
                fg_bin = base_binary_name(fg_cmd)
                fg_pid = info["fg_pid"]
                if fg_bin in VIM_NAMES:
                    pane_rec["mode"] = "vim"
                    pane_rec["cmdline"] = fg_cmd
                    live_sess = LIVE_VIM_DIR / f"{fg_pid}.vim"
                    if live_sess.is_file():
                        rel_sess = f"vim/pane_{pane_counter}.vim"
                        shutil.copy2(live_sess, snap_dir / rel_sess)
                        pane_rec["vim_session"] = rel_sess
                        vfiles = extract_vim_files_from_session(snap_dir / rel_sess)
                    else:
                        vfiles = vim_open_files(fg_pid, fg_cmd, info["fg_cwd"])
                        pane_rec["cmdline"] = [fg_cmd[0] if fg_cmd else "vim"] + vfiles
                    pane_rec["vim_files"] = vfiles
                    vfiles_out.extend(vfiles)
                elif is_relaunchable(fg_cmd):
                    pane_rec["mode"] = "command"
                    pane_rec["cmdline"] = fg_cmd
            return pane_rec, vfiles_out

        # Score every (client, shell) pair so exact filename/command/cwd matches win globally
        # instead of earlier windows stealing a later window's exact match.
        def _match_score(c: dict[str, Any], info: dict[str, Any]) -> int:
            title = (c.get("title") or "").strip()
            title_low = title.lower()
            score = 0
            fg_cmd = info["fg_cmd"] or []
            fg_bin = base_binary_name(fg_cmd).lower()
            fg_cwd = info["fg_cwd"] or ""
            cwd_base = os.path.basename(fg_cwd.rstrip("/")).lower()
            home_cwd = fg_cwd.replace(str(Path.home()), "~", 1).lower()

            # Strongest signal: file/arg basename appears in title (e.g. "questions.md", "Rte.c", "notes/answers.md")
            for arg in fg_cmd[1:]:
                if arg.startswith("-") or arg.startswith("+"):
                    continue
                arg_low = arg.lower()
                arg_base = os.path.basename(arg.rstrip("/")).lower()
                if arg_low and len(arg_low) >= 3 and arg_low in title_low:
                    score += 24
                elif arg_base and len(arg_base) >= 3 and arg_base in title_low:
                    score += 20

            # Full ~/path or cwd basename in title
            if home_cwd and home_cwd != "~" and home_cwd in title_low:
                score += 12
            elif cwd_base and cwd_base != os.path.basename(str(Path.home())).lower() and cwd_base in title_low:
                score += 7

            # Case-insensitive foreground binary match (handles "vim" vs "- VIM", "agy", "less", etc.)
            if fg_bin and fg_bin not in SHELL_NAMES and fg_bin in title_low:
                score += 8
            return score

        valid_clients = [c for c in clients if safe_ws_key(c) is not None]
        pairs: list[tuple[int, int, int]] = []
        for ci, c in enumerate(valid_clients):
            for si, info in enumerate(shell_infos):
                sc = _match_score(c, info)
                if sc > 0:
                    pairs.append((sc, ci, si))
        pairs.sort(key=lambda x: -x[0])

        assigned: dict[int, dict[str, Any]] = {}
        for _sc, ci, si in pairs:
            if ci in assigned or shell_infos[si]["used"]:
                continue
            shell_infos[si]["used"] = True
            assigned[ci] = shell_infos[si]

        pid_captured: list[dict[str, Any]] = []
        for ci, c in enumerate(valid_clients):
            ws_id = safe_ws_key(c)
            if ws_id is None:
                continue
            title = (c.get("title") or "").strip()
            best_info = assigned.get(ci)
            if best_info is None:
                best_info = next((i for i in shell_infos if not i["used"]), None)
                if best_info is not None:
                    best_info["used"] = True

            pane_rec, vim_files_in_win = _make_pane(best_info, title, True)
            pid_captured.append({
                "type": "kitty",
                "workspace": ws_id,
                "class": c.get("class") or "kitty",
                "title": title,
                "floating": bool(c.get("floating")),
                "_addr": c.get("address") or "",
                "ipc_captured": False,
                "tabs": [{
                    "title": title or "shell",
                    "layout": "splits",
                    "is_focused": True,
                    "panes": [pane_rec],
                }],
                "vim_files": sorted(set(vim_files_in_win)),
            })

        # Attach any extra child shells (inactive tabs/splits in --single-instance) to the
        # closest NORMAL-workspace OS window by shared CWD prefix (never dump them into scratchpad).
        normal_wins = [w for w in pid_captured if w["workspace"] != "scratchpad"]
        target_pool = normal_wins if normal_wins else pid_captured
        if target_pool:
            for info in shell_infos:
                if info["used"]:
                    continue
                info["used"] = True
                target_win = target_pool[0]
                best_prefix = -1
                for win in target_pool:
                    w_cwd = win["tabs"][0]["panes"][0]["cwd"]
                    try:
                        common = len(os.path.commonpath([w_cwd, info["fg_cwd"]]))
                    except ValueError:
                        common = 0
                    if common > best_prefix:
                        best_prefix = common
                        target_win = win
                tab_label = os.path.basename(info["fg_cwd"].rstrip("/")) or "shell"
                pane_rec, vfiles = _make_pane(info, tab_label, False)
                target_win["tabs"].append({
                    "title": tab_label,
                    "layout": "splits",
                    "is_focused": False,
                    "panes": [pane_rec],
                })
                if vfiles:
                    target_win["vim_files"] = sorted(set(target_win["vim_files"] + vfiles))

        captured.extend(pid_captured)

    return captured


def build_gui_launch_cmd(cls: str, pid: int) -> list[str]:
    cls_low = (cls or "").lower()
    cmdline = read_proc_cmdline(pid) if pid > 0 else []

    if cls_low in GUI_CLASS_MAP:
        base_cmd = list(GUI_CLASS_MAP[cls_low])
        if cls_low in PRESERVE_ARGS_CLASSES and len(cmdline) > 1:
            # Keep non-flag existing file/directory arguments
            for arg in cmdline[1:]:
                if not arg.startswith("-") and (os.path.exists(arg) or "://" in arg):
                    base_cmd.append(arg)
        return base_cmd

    if cmdline:
        exe = cmdline[0]
        if shutil.which(exe) or os.path.isfile(exe):
            return cmdline

    # Last resort: lowercase class name if it exists in PATH
    if cls_low and shutil.which(cls_low):
        return [cls_low]
    return []


def compute_state_hash(windows: list[dict[str, Any]]) -> str:
    skeleton = []
    for w in windows:
        if w["type"] == "kitty":
            tabs_sk = [
                [
                    (p["cwd"], p["mode"], tuple(p["cmdline"]), tuple(p["vim_files"]))
                    for p in t["panes"]
                ]
                for t in w["tabs"]
            ]
            skeleton.append(("kitty", w["workspace"], tabs_sk))
        else:
            skeleton.append(("gui", w["workspace"], w["class"], tuple(w.get("launch_cmd") or [])))
    skeleton.sort(key=str)
    return hashlib.sha256(json.dumps(skeleton, sort_keys=True).encode()).hexdigest()[:16]


def load_all_manifests() -> list[dict[str, Any]]:
    ensure_dirs()
    items: list[dict[str, Any]] = []
    for d in SNAPSHOTS_DIR.iterdir():
        if not d.is_dir():
            continue
        mf = d / "manifest.json"
        if not mf.is_file():
            continue
        try:
            data = json.loads(mf.read_text(encoding="utf-8"))
            data["_dir"] = str(d)
            # Compute disk footprint in KB
            total_bytes = sum(f.stat().st_size for f in d.rglob("*") if f.is_file())
            data["size_kb"] = max(1, round(total_bytes / 1024))
            items.append(data)
        except Exception:
            continue
    items.sort(key=lambda x: (not bool(x.get("pinned")), -float(x.get("epoch", 0))))
    return items


def prune_snapshots() -> None:
    manifests = load_all_manifests()
    autosaves = [m for m in manifests if m.get("kind") == "autosave" and not m.get("pinned")]
    shutdowns = [m for m in manifests if m.get("kind") == "shutdown" and not m.get("pinned")]

    autosaves.sort(key=lambda x: -float(x.get("epoch", 0)))
    shutdowns.sort(key=lambda x: -float(x.get("epoch", 0)))

    for victim in autosaves[MAX_AUTOSAVES:] + shutdowns[MAX_SHUTDOWN_SAVES:]:
        shutil.rmtree(victim["_dir"], ignore_errors=True)


def annotate_hypr_groups(windows: list[dict[str, Any]], clients: list[dict[str, Any]]) -> None:
    """Record Hyprland group membership (tabbed groups) as {"group": n, "group_pos": i} on
    each captured window, then drop the transient live address."""
    grouped_by_addr = {c.get("address"): (c.get("grouped") or []) for c in clients}
    group_ids: dict[tuple[str, ...], int] = {}
    for w in windows:
        addr = w.pop("_addr", "")
        members = grouped_by_addr.get(addr) or []
        if len(members) < 2 or addr not in members:
            continue
        key = tuple(members)
        gid = group_ids.setdefault(key, len(group_ids))
        w["group"] = gid
        w["group_pos"] = members.index(addr)


def capture_windows(
    clients: list[dict[str, Any]],
    snap_dir: Path,
    ws_filter: set[int | str] | None,
) -> dict[str, Any]:
    """Capture kitty (tabs/splits/vim/scrollback) and GUI windows into snap_dir."""
    kitty_clients: list[dict[str, Any]] = []
    gui_clients: list[dict[str, Any]] = []

    for c in clients:
        if not c.get("mapped", True):
            continue
        cls = c.get("class") or ""
        if is_ignored_class(cls):
            continue
        ws_id = safe_ws_key(c)
        if ws_id is None:
            continue
        if ws_filter is not None and ws_id not in ws_filter:
            continue
        if is_kitty_class(cls):
            kitty_clients.append(c)
        else:
            gui_clients.append(c)

    kitty_windows, matched_addrs, ipc_used = capture_kitty_via_ipc(kitty_clients, snap_dir, ws_filter)
    unmatched_kitty = [c for c in kitty_clients if (c.get("address") or "") not in matched_addrs]
    fallback_kitty = capture_kitty_fallback(unmatched_kitty, snap_dir, ws_filter)
    all_kitty = kitty_windows + fallback_kitty

    gui_windows: list[dict[str, Any]] = []
    seen_singleton_per_ws: set[tuple[int | str, str]] = set()
    for c in gui_clients:
        cls = c.get("class") or ""
        ws_id = safe_ws_key(c)
        if ws_id is None:
            continue
        pid = int(c.get("pid") or 0)
        launch_cmd = build_gui_launch_cmd(cls, pid)
        if not launch_cmd:
            continue
        cls_low = cls.lower()
        if cls_low in SINGLETON_CLASSES:
            key = (ws_id, cls_low)
            if key in seen_singleton_per_ws:
                continue
            seen_singleton_per_ws.add(key)
        gui_windows.append({
            "type": "gui",
            "workspace": ws_id,
            "class": cls,
            "title": c.get("title") or cls,
            "floating": bool(c.get("floating")),
            "cwd": read_proc_cwd(pid) if pid > 0 else str(Path.home()),
            "launch_cmd": launch_cmd,
            "singleton": cls_low in SINGLETON_CLASSES,
            "_addr": c.get("address") or "",
        })

    all_windows = sorted(all_kitty + gui_windows, key=lambda w: (ws_sort_key(w["workspace"]), w["type"]))
    annotate_hypr_groups(all_windows, clients)
    return {
        "all_windows": all_windows,
        "all_kitty": all_kitty,
        "gui_windows": gui_windows,
        "fallback_kitty": fallback_kitty,
        "ipc_used": ipc_used,
    }


def build_ws_breakdown(all_windows: list[dict[str, Any]], ws_ids: list[int | str]) -> list[dict[str, Any]]:
    """Per-workspace summary rows (VIM / cmd / SH / app entries) rendered by SessionPanel.qml."""
    # Per-workspace summary for QML inspection & cherry-picking
    home_str = str(Path.home())

    def _short_dir(p: str) -> str:
        if not p:
            return ""
        s = p.replace(home_str, "~", 1) if p.startswith(home_str) else p
        parts = [x for x in s.split("/") if x]
        if len(parts) <= 3:
            return s
        prefix = "~" if s.startswith("~") else ""
        return (prefix + "/…/" if prefix else "…/") + "/".join(parts[-2:])

    ws_breakdown: list[dict[str, Any]] = []
    for wid in ws_ids:
        ws_wins = [w for w in all_windows if w["workspace"] == wid]
        ws_k = sum(1 for w in ws_wins if w["type"] == "kitty")
        ws_g = [w["class"] for w in ws_wins if w["type"] == "gui"]
        ws_v: list[str] = []
        ws_tabs = 0
        ws_panes = 0
        ws_dirs: list[str] = []
        ws_cmds: list[str] = []
        entries: list[dict[str, Any]] = []
        shell_dir_counts: dict[str, int] = {}

        for w in ws_wins:
            ws_v.extend(w.get("vim_files") or [])
            if w["type"] == "kitty":
                for t in w.get("tabs") or []:
                    ws_tabs += 1
                    for p in t.get("panes") or []:
                        ws_panes += 1
                        sd = _short_dir(p.get("cwd") or "") or "~"
                        if sd != "~" and sd not in ws_dirs:
                            ws_dirs.append(sd)
                        mode = p.get("mode") or "shell"
                        if mode == "vim":
                            vnames = [os.path.basename(f) for f in (p.get("vim_files") or [])]
                            lbl = ", ".join(vnames[:3]) + (f" +{len(vnames)-3}" if len(vnames) > 3 else "")
                            entries.append({
                                "kind": "vim",
                                "label": lbl or "vim",
                                "sub": sd,
                                "count": 1,
                            })
                            if "vim" not in ws_cmds:
                                ws_cmds.append("vim")
                        elif mode == "command" and p.get("cmdline"):
                            b = base_binary_name(p["cmdline"])
                            if b and b not in ws_cmds:
                                ws_cmds.append(b)
                            cmd_preview = " ".join(p["cmdline"][:3])
                            if len(cmd_preview) > 48:
                                cmd_preview = cmd_preview[:45] + "…"
                            entries.append({
                                "kind": "cmd",
                                "label": cmd_preview,
                                "sub": sd,
                                "count": 1,
                            })
                        else:
                            shell_dir_counts[sd] = shell_dir_counts.get(sd, 0) + 1
            else:
                entries.append({
                    "kind": "gui",
                    "app_class": w.get("class") or "",
                    "label": w.get("title") or w.get("class") or "app",
                    "sub": w.get("class") or "",
                    "count": 1,
                })

        for sd, cnt in sorted(shell_dir_counts.items(), key=lambda kv: (-kv[1], kv[0])):
            entries.append({
                "kind": "shell",
                "label": sd,
                "sub": "zsh",
                "count": cnt,
            })

        ws_breakdown.append({
            "id": wid,
            "kitty_count": ws_k,
            "tab_count": ws_tabs,
            "pane_count": ws_panes,
            "gui_apps": sorted(set(ws_g)),
            "window_count": len(ws_wins),
            "dirs": ws_dirs[:3],
            "commands": ws_cmds[:5],
            "vim_files": sorted(set(ws_v)),
            "entries": entries[:16],
        })

    return ws_breakdown


def cmd_save(args: argparse.Namespace) -> int:
    ensure_dirs()
    clients = get_hypr_clients()
    if not clients:
        if args.notify:
            notify("Session Manager", "No Hyprland windows detected (compositor unreachable).", "low")
        print(json.dumps({"ok": False, "error": "no_clients"}))
        return 1

    ws_filter = parse_ws_filter(args.workspaces)

    now = datetime.now().astimezone()
    snap_id = now.strftime("%Y-%m-%d_%H-%M-%S")
    if args.kind != "manual":
        snap_id = f"{args.kind}_{snap_id}"

    # Ensure unique directory name
    snap_dir = SNAPSHOTS_DIR / snap_id
    suffix = 1
    while snap_dir.exists():
        snap_dir = SNAPSHOTS_DIR / f"{snap_id}_{suffix}"
        suffix += 1
    snap_id = snap_dir.name
    snap_dir.mkdir(parents=True, exist_ok=True)

    cap = capture_windows(clients, snap_dir, ws_filter)
    all_windows = cap["all_windows"]
    all_kitty = cap["all_kitty"]
    gui_windows = cap["gui_windows"]
    fallback_kitty = cap["fallback_kitty"]
    ipc_used = cap["ipc_used"]
    if not all_windows:
        shutil.rmtree(snap_dir, ignore_errors=True)
        if args.notify:
            notify("Session Manager", "Nothing matching to save.", "low")
        print(json.dumps({"ok": False, "error": "empty_session"}))
        return 0

    state_hash = compute_state_hash(all_windows)
    if args.if_changed:
        existing = [m for m in load_all_manifests() if m.get("kind") == args.kind]
        existing.sort(key=lambda x: -float(x.get("epoch", 0)))
        if existing and existing[0].get("hash") == state_hash:
            shutil.rmtree(snap_dir, ignore_errors=True)
            print(json.dumps({"ok": True, "skipped": True, "reason": "unchanged"}))
            return 0

    ws_ids = sorted({w["workspace"] for w in all_windows}, key=ws_sort_key)
    all_vim_files: list[str] = []
    tab_count = 0
    pane_count = 0
    for kw in all_kitty:
        all_vim_files.extend(kw.get("vim_files") or [])
        tabs = kw.get("tabs") or []
        tab_count += len(tabs)
        pane_count += sum(len(t.get("panes") or []) for t in tabs)

    unique_vim_files = sorted(set(all_vim_files))
    ws_breakdown = build_ws_breakdown(all_windows, ws_ids)

    display_name = (args.name or "").strip()
    pinned = bool(args.pin) or (bool(display_name) and args.kind == "manual")
    if not display_name:
        if args.kind == "shutdown":
            display_name = f"Pre-Shutdown ({now.strftime('%b %d %H:%M')})"
        elif args.kind == "autosave":
            display_name = f"Autosave ({now.strftime('%H:%M')})"
        else:
            display_name = f"Snapshot ({now.strftime('%b %d %H:%M')})"

    manifest = {
        "id": snap_id,
        "name": display_name,
        "kind": args.kind,
        "pinned": pinned,
        "created_at": now.isoformat(),
        "display_time": now.strftime("%b %d · %H:%M"),
        "epoch": now.timestamp(),
        "kitty_ipc_used": ipc_used and len(fallback_kitty) == 0,
        "partial_fallback": len(fallback_kitty) > 0,
        "workspaces_filter": sorted(ws_filter, key=ws_sort_key) if ws_filter else None,
        "hash": state_hash,
        "windows": all_windows,
        "summary": {
            "workspace_ids": ws_ids,
            "workspaces": ws_breakdown,
            "window_count": len(all_windows),
            "kitty_count": len(all_kitty),
            "tab_count": tab_count,
            "pane_count": pane_count,
            "gui_count": len(gui_windows),
            "gui_apps": sorted({w["class"] for w in gui_windows}),
            "vim_files": [os.path.basename(f) for f in unique_vim_files[:20]],
            "vim_file_count": len(unique_vim_files),
        },
    }

    (snap_dir / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    prune_snapshots()

    if args.notify:
        fb_note = " (fallback mode — restart kitty for scrollback)" if fallback_kitty else ""
        notify(
            f"Saved: {display_name}",
            f"{len(ws_ids)} workspaces · {len(all_kitty)} kitty · {len(gui_windows)} apps · {len(unique_vim_files)} vim files{fb_note}",
        )

    print(json.dumps({"ok": True, "id": snap_id, "name": display_name, "summary": manifest["summary"]}))
    return 0


def _split_locations_for_tab(tab: dict[str, Any]) -> list[str]:
    """Derive launch --location flags (vsplit/hsplit) from Kitty splits layout_state pairs tree."""
    panes = tab.get("panes") or []
    if tab.get("layout") != "splits" or len(panes) <= 1:
        return [""] * len(panes)
    lstate = tab.get("layout_state") or {}
    pairs = lstate.get("pairs")
    if not isinstance(pairs, dict):
        return [""] + ["vsplit"] * (len(panes) - 1)

    # Walk the pairs tree in order; each second branch inherits its parent's split axis
    axes: list[str] = []

    def _walk(node: Any, split_loc: str) -> None:
        if isinstance(node, int):
            axes.append(split_loc)
        elif isinstance(node, dict):
            is_horiz = node.get("horizontal", True)
            # In Kitty splits: horizontal=True places panes side-by-side (vsplit);
            # horizontal=False stacks panes top/bottom (hsplit).
            child_loc = "vsplit" if is_horiz else "hsplit"
            if "one" in node and node["one"] is not None:
                _walk(node["one"], split_loc)
            if "two" in node and node["two"] is not None:
                _walk(node["two"], child_loc)

    _walk(pairs, "")
    while len(axes) < len(panes):
        axes.append("vsplit")
    return axes[:len(panes)]


def build_kitty_session_file(win: dict[str, Any], snap_dir: Path, out_path: Path) -> None:
    lines: list[str] = []
    tabs = win.get("tabs") or []
    # Exactly one `focus`: the active pane of the tab that was active (kitty keeps the last
    # `focus` it sees, so one per tab would always land on the last tab).
    focus_tab = next((i for i, t in enumerate(tabs) if t.get("is_focused")), 0)
    for t_idx, tab in enumerate(tabs):
        layout = tab.get("layout") or "splits"
        # No explicit tab names: kitty's session `title`/`new_tab <name>` pins the name forever,
        # so a stale saved title ("foo.c - VIM") would stick on a plain shell. Let kitty keep
        # titles dynamic from the running program instead.
        if t_idx > 0:
            lines.append("new_tab")
        lines.append(f"layout {layout}")

        split_locs = _split_locations_for_tab(tab)
        tab_panes = tab.get("panes") or []
        focus_pane = next((i for i, p in enumerate(tab_panes) if p.get("is_focused")), 0)
        for p_idx, pane in enumerate(tab_panes):
            cwd = pane.get("cwd") or str(Path.home())
            if not os.path.isdir(cwd):
                cwd = str(Path.home())
            lines.append(f"cd {cwd}")

            loc = split_locs[p_idx] if p_idx < len(split_locs) else ""
            loc_flag = f"--location={loc} " if loc else ""

            mode = pane.get("mode") or "shell"
            if mode == "vim":
                rel_sess = pane.get("vim_session")
                sess_path = (snap_dir / rel_sess) if rel_sess else None
                if sess_path and sess_path.is_file():
                    cmd_str = f"vim -S {shlex.quote(str(sess_path))}; exec zsh"
                    lines.append(f"launch {loc_flag}zsh -ic {shlex.quote(cmd_str)}")
                elif pane.get("cmdline"):
                    cmd_str = shlex.join(pane["cmdline"]) + "; exec zsh"
                    lines.append(f"launch {loc_flag}zsh -ic {shlex.quote(cmd_str)}")
                else:
                    lines.append(f"launch {loc_flag}zsh")
            elif mode == "command" and pane.get("cmdline"):
                cmd_str = shlex.join(pane["cmdline"]) + "; exec zsh"
                lines.append(f"launch {loc_flag}zsh -ic {shlex.quote(cmd_str)}")
            else:
                rel_scroll = pane.get("scrollback_file")
                scroll_path = (snap_dir / rel_scroll) if rel_scroll else None
                if scroll_path and scroll_path.is_file():
                    cmd_str = f"gzip -dc {shlex.quote(str(scroll_path))}; exec zsh"
                    lines.append(f"launch {loc_flag}zsh -c {shlex.quote(cmd_str)}")
                else:
                    lines.append(f"launch {loc_flag}zsh")

            if t_idx == focus_tab and p_idx == focus_pane:
                lines.append("focus")

    out_path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def restore_groups(
    windows: list[dict[str, Any]],
    expected: list[tuple[int, str, int | str]],
    resolved_addr: dict[int, str],
    recorder: OpenWindowRecorder,
    pre_existing: set[str],
    timeout_sec: float = 12.0,
) -> int:
    """Match newly opened windows to snapshot entries (launch order + class), then rebuild
    the saved Hyprland groups."""
    group_members: dict[int, list[int]] = {}
    for idx, w in enumerate(windows):
        if "group" in w:
            group_members.setdefault(int(w["group"]), []).append(idx)
    wanted = {i for m in group_members.values() if len(m) >= 2 for i in m}
    if not wanted:
        recorder.stop()
        return 0

    def _resolve() -> None:
        live = {c.get("address"): c for c in get_hypr_clients()}
        used = set(resolved_addr.values())
        # Drop matches whose window is gone (e.g. Discord's updater splash).
        for i, a in list(resolved_addr.items()):
            if a not in live:
                del resolved_addr[i]
                used.discard(a)
        for idx, cls, _ws in expected:
            if idx in resolved_addr:
                continue
            for addr, ev_cls, _ in recorder.events:
                if addr in used or addr in pre_existing or addr not in live:
                    continue
                exact = cls.startswith("kitty")
                if (ev_cls.lower() == cls) if exact else classes_match(cls, ev_cls):
                    resolved_addr[idx] = addr
                    used.add(addr)
                    break
            else:
                # Late class change (Electron sets app_id after mapping): match on live class + ws.
                for addr, c in live.items():
                    if addr in used or addr in pre_existing:
                        continue
                    if classes_match(cls, c.get("class") or "") and safe_ws_key(c) == _ws:
                        resolved_addr[idx] = addr
                        used.add(addr)
                        break

    deadline = time.monotonic() + timeout_sec
    while True:
        _resolve()
        if wanted <= set(resolved_addr) or time.monotonic() > deadline:
            break
        time.sleep(0.25)
    recorder.stop()
    time.sleep(0.3)  # let freshly mapped windows settle into the layout

    groups: list[list[str]] = []
    for _gid, members in sorted(group_members.items()):
        ordered = sorted(members, key=lambda i: windows[i].get("group_pos", 0))
        addrs = [resolved_addr[i] for i in ordered if i in resolved_addr]
        if len(addrs) >= 2:
            groups.append(addrs)
    return rebuild_hypr_groups(groups)


def cmd_restore(args: argparse.Namespace) -> int:
    ensure_dirs()
    snap_dir = SNAPSHOTS_DIR / args.id
    mf = snap_dir / "manifest.json"
    if not mf.is_file():
        print(json.dumps({"ok": False, "error": "not_found"}))
        return 1

    manifest = json.loads(mf.read_text(encoding="utf-8"))
    windows: list[dict[str, Any]] = manifest.get("windows") or []

    ws_filter = parse_ws_filter(args.workspaces)
    if ws_filter is not None:
        windows = [w for w in windows if w.get("workspace") in ws_filter]

    if not windows:
        print(json.dumps({"ok": False, "error": "no_matching_windows"}))
        return 0

    # ── Project switch: (optionally save, then) close the current session first ──
    saved_id: str | None = None
    closed_count = 0
    still_open = 0
    kept_notes: list[str] = []
    reuse_addr: dict[int, str] = {}  # snapshot window index -> live window kept & moved instead of relaunching
    if args.switch:
        args.offset_workspaces = False  # the old windows are going away; keep original workspace IDs
        if not args.dry_run:
            detach_from_terminal()
            if args.save_first:
                saved_id = save_before_switch(manifest.get("name", args.id))
                if saved_id is None:
                    # Never close anything we failed to back up.
                    notify("Switch aborted", "Could not save the current session; nothing was closed.", "critical")
                    print(json.dumps({"ok": False, "error": "save_failed"}))
                    return 1

        candidates = switch_close_candidates(
            get_hypr_clients(),
            include_scratchpad=any(w.get("workspace") == "scratchpad" for w in windows),
        )
        # Single-instance apps the snapshot wants (Zen, Discord, Code...) are kept and moved
        # rather than closed + relaunched: faster, and they restore their own tabs/state anyway.
        for idx, w in enumerate(windows):
            if w["type"] != "gui" or not w.get("singleton"):
                continue
            for c in candidates:
                addr = c.get("address") or ""
                if addr not in reuse_addr.values() and classes_match(w.get("class") or "", c.get("class") or ""):
                    reuse_addr[idx] = addr
                    break

        to_close = [c for c in candidates if c.get("address") not in reuse_addr.values()]
        if args.dry_run:
            closed_count = len(to_close)
        else:
            res = close_for_switch(to_close)
            closed_count = res["closed"]
            still_open = len(res["kept"])
            kept_notes = res["kept"]

    live_clients = get_hypr_clients()
    running_classes = {(c.get("class") or "").lower() for c in live_clients}
    pre_existing_addrs = {
        (c.get("address") if str(c.get("address", "")).startswith("0x") else f"0x{c.get('address', '')}")
        for c in live_clients
        if c.get("address")
    }

    # Workspace mapping (identity by default, or shifted onto empty workspaces if --offset;
    # scratchpad always stays in special:scratchpad)
    orig_ws_ids = sorted({w.get("workspace", 1) for w in windows}, key=ws_sort_key)
    ws_map: dict[int | str, int | str] = {wid: wid for wid in orig_ws_ids}
    if args.offset_workspaces:
        occupied = {
            int(w.get("id")) for w in get_hypr_workspaces()
            if isinstance(w.get("id"), int) and int(w.get("id")) >= 1
        }
        next_free = (max(occupied) + 1) if occupied else 1
        ws_map = {}
        for wid in orig_ws_ids:
            if wid == "scratchpad":
                ws_map[wid] = "scratchpad"
                continue
            while next_free in occupied:
                next_free += 1
            ws_map[wid] = next_free
            occupied.add(next_free)
            next_free += 1

    tmp_sess_dir = Path("/tmp/session-manager-restore")
    tmp_sess_dir.mkdir(parents=True, exist_ok=True)

    launched_kitty = 0
    launched_gui = 0
    skipped_gui = 0
    pending_placements: list[dict[str, Any]] = []

    # Connect to Hyprland event socket BEFORE launching GUI apps so we catch every openwindow
    # and move each app straight to its target workspace regardless of mouse position.
    ev_sock = None if args.dry_run else connect_hypr_socket2()

    # Hyprland tabbed groups: record which new window belongs to which snapshot entry.
    need_groups = (not args.dry_run) and any("group" in w for w in windows)
    recorder = OpenWindowRecorder() if need_groups else None
    if recorder is not None:
        recorder.start()
    expected: list[tuple[int, str, int | str]] = []  # (snapshot idx, class, target ws) in launch order
    resolved_addr: dict[int, str] = dict(reuse_addr)

    for idx, w in enumerate(windows):
        target_ws = ws_map[w.get("workspace", 1)]

        if w["type"] == "kitty":
            sess_file = tmp_sess_dir / f"{args.id}_{idx}.session"
            build_kitty_session_file(w, snap_dir, sess_file)

            if args.dry_run:
                launched_kitty += 1
                continue

            if target_ws == "scratchpad":
                cmd = [
                    "kitty", "--single-instance",
                    "--class", "kitty-ws-scratchpad",
                    "--session", str(sess_file),
                ]
                subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
            elif isinstance(target_ws, int) and 1 <= target_ws <= MAX_KITTY_WS_RULE:
                # Uses static hyprland.lua window_rule (kitty-ws-N -> workspace N silent)
                # so we keep --single-instance RAM savings AND exact workspace placement.
                cmd = [
                    "kitty", "--single-instance",
                    "--class", f"kitty-ws-{target_ws}",
                    "--session", str(sess_file),
                ]
                subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
            else:
                # Fallback for workspace > 15: standalone instance placed via watcher
                subprocess.Popen(
                    ["kitty", "--session", str(sess_file)],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    start_new_session=True,
                )
                pending_placements.append({
                    "class": "kitty",
                    "target_ws": target_ws,
                    "done": False,
                    "keep_alive": False,
                })
            if target_ws == "scratchpad":
                expected.append((idx, "kitty-ws-scratchpad", target_ws))
            elif isinstance(target_ws, int) and 1 <= target_ws <= MAX_KITTY_WS_RULE:
                expected.append((idx, f"kitty-ws-{target_ws}", target_ws))
            else:
                expected.append((idx, "kitty", target_ws))
            launched_kitty += 1
            time.sleep(0.08)

        elif w["type"] == "gui":
            cls_low = (w.get("class") or "").lower()
            if idx in reuse_addr:
                if not args.dry_run:
                    hypr_move_window_silent(reuse_addr[idx], target_ws)
                skipped_gui += 1
                continue
            if args.skip_running and w.get("singleton") and cls_low in running_classes:
                skipped_gui += 1
                continue
            launch_cmd = w.get("launch_cmd") or []
            if not launch_cmd:
                continue
            if args.dry_run:
                launched_gui += 1
                continue
            cwd = w.get("cwd") or str(Path.home())
            if not os.path.isdir(cwd):
                cwd = str(Path.home())
            pending_placements.append({
                "class": cls_low,
                "target_ws": target_ws,
                "done": False,
                "keep_alive": cls_low in SPLASH_APPS,
            })
            # Spawn straight onto the target workspace via an exec rule so the window never
            # maps on the focused workspace (where it could be auto-grouped with existing
            # windows). The socket2 watcher above stays as a fallback for apps whose real
            # window comes from a different PID (e.g. Electron updater -> main handoff).
            shell_cmd = f"cd {shlex.quote(cwd)} && exec {shlex.join(launch_cmd)}"
            if not hypr_exec_on_workspace(target_ws, shell_cmd):
                subprocess.Popen(
                    launch_cmd,
                    cwd=cwd,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    start_new_session=True,
                )
            running_classes.add(cls_low)
            expected.append((idx, cls_low, target_ws))
            launched_gui += 1
            time.sleep(0.10)

    if args.notify and not args.dry_run:
        skip_msg = f" ({skipped_gui} already open)" if skipped_gui else ""
        body = f"{launched_kitty} kitty · {launched_gui} apps{skip_msg}"
        if args.switch:
            body = f"Closed {closed_count} windows · " + body
            if saved_id:
                body += "\nPrevious session saved"
            if kept_notes:
                body += "\nLeft open (still running): " + ", ".join(kept_notes[:4])
                if len(kept_notes) > 4:
                    body += f" +{len(kept_notes) - 4}"
        notify(
            f"{'Switched to' if args.switch else 'Restored'}: {manifest.get('name', args.id)}",
            body,
            "critical" if kept_notes else "normal",
        )

    if not args.dry_run:
        # Closing the focused window / spawning on hidden workspaces can leave keyboard focus
        # on a window you can't see; hand it back to whatever is under the mouse right away.
        time.sleep(0.3)
        refocus_under_cursor()

    # Place GUI apps in the background (Discord's splash handoff can take ~10-20s) so groups
    # are rebuilt as soon as their windows exist instead of after that wait.
    watcher = None
    if not args.dry_run and pending_placements:
        watcher = threading.Thread(
            target=watch_and_place_windows,
            args=(ev_sock, pending_placements, pre_existing_addrs),
            kwargs={"timeout_sec": 22.0},
            daemon=True,
        )
        watcher.start()
    elif ev_sock is not None:
        ev_sock.close()

    groups_built = 0
    if recorder is not None:
        groups_built = restore_groups(windows, expected, resolved_addr, recorder, pre_existing_addrs)

    if watcher is not None:
        watcher.join()

    if not args.dry_run:
        refocus_under_cursor()

    print(json.dumps({
        "ok": True,
        "launched_kitty": launched_kitty,
        "launched_gui": launched_gui,
        "skipped_gui": skipped_gui,
        "ws_map": ws_map,
        "switch": bool(args.switch),
        "closed": closed_count,
        "still_open": still_open,
        "kept": kept_notes,
        "reused": len(reuse_addr),
        "groups_built": groups_built,
        "saved_id": saved_id,
    }))
    return 0


def cmd_list(args: argparse.Namespace) -> int:
    manifests = load_all_manifests()
    # Strip heavy per-pane details for compact UI listing
    compact = []
    for m in manifests:
        compact.append({
            "id": m.get("id"),
            "name": m.get("name"),
            "kind": m.get("kind", "manual"),
            "pinned": bool(m.get("pinned")),
            "display_time": m.get("display_time", ""),
            "created_at": m.get("created_at", ""),
            "epoch": m.get("epoch", 0),
            "size_kb": m.get("size_kb", 1),
            "kitty_ipc_used": bool(m.get("kitty_ipc_used")),
            "partial_fallback": bool(m.get("partial_fallback")),
            "summary": m.get("summary", {}),
        })
    print(json.dumps(compact))
    return 0


def cmd_live_workspaces(args: argparse.Namespace) -> int:
    """Preview of what `save` would capture right now, in the same per-workspace format as a
    snapshot's summary (so the panel can show live contents while naming a new profile)."""
    import tempfile
    clients = get_hypr_clients()
    with tempfile.TemporaryDirectory(prefix="sm-preview-") as tmp:
        cap = capture_windows(clients, Path(tmp), None)
    all_windows = cap["all_windows"]
    ws_ids = sorted({w["workspace"] for w in all_windows}, key=ws_sort_key)
    print(json.dumps(build_ws_breakdown(all_windows, ws_ids)))
    return 0


def cmd_pin(args: argparse.Namespace) -> int:
    mf = SNAPSHOTS_DIR / args.id / "manifest.json"
    if not mf.is_file():
        return 1
    data = json.loads(mf.read_text(encoding="utf-8"))
    data["pinned"] = not bool(args.unpin) if args.unpin else (not bool(data.get("pinned")) if args.toggle else True)
    mf.write_text(json.dumps(data, indent=2), encoding="utf-8")
    print(json.dumps({"ok": True, "id": args.id, "pinned": data["pinned"]}))
    return 0


def cmd_rename(args: argparse.Namespace) -> int:
    mf = SNAPSHOTS_DIR / args.id / "manifest.json"
    if not mf.is_file():
        return 1
    name = args.name.strip()
    if not name:
        return 1
    data = json.loads(mf.read_text(encoding="utf-8"))
    data["name"] = name
    data["pinned"] = True
    mf.write_text(json.dumps(data, indent=2), encoding="utf-8")
    print(json.dumps({"ok": True, "id": args.id, "name": name}))
    return 0


def cmd_delete(args: argparse.Namespace) -> int:
    target = SNAPSHOTS_DIR / args.id
    if target.is_dir() and target.parent == SNAPSHOTS_DIR:
        shutil.rmtree(target, ignore_errors=True)
        print(json.dumps({"ok": True, "id": args.id}))
        return 0
    return 1


def main() -> int:
    parser = argparse.ArgumentParser(description="Hyprland + Kitty + Vim Session Manager")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_save = sub.add_parser("save")
    p_save.add_argument("--name", default="", help="Profile/snapshot name")
    p_save.add_argument("--kind", choices=["manual", "shutdown", "autosave"], default="manual")
    p_save.add_argument("--workspaces", default="", help="Comma-separated workspace IDs to capture")
    p_save.add_argument("--pin", action="store_true")
    p_save.add_argument("--if-changed", action="store_true")
    p_save.add_argument("--notify", action="store_true")
    p_save.set_defaults(func=cmd_save)

    p_res = sub.add_parser("restore")
    p_res.add_argument("id")
    p_res.add_argument("--workspaces", default="", help="Comma-separated workspace IDs to restore")
    p_res.add_argument("--skip-running", action="store_true", default=False)
    p_res.add_argument("--offset-workspaces", action="store_true", default=False)
    p_res.add_argument("--switch", action="store_true",
                       help="Close current windows on normal workspaces before restoring (project switch)")
    p_res.add_argument("--save-first", action="store_true",
                       help="With --switch: snapshot the current session before closing it")
    p_res.add_argument("--dry-run", action="store_true")
    p_res.add_argument("--notify", action="store_true")
    p_res.set_defaults(func=cmd_restore)

    p_list = sub.add_parser("list")
    p_list.set_defaults(func=cmd_list)

    p_live = sub.add_parser("live-workspaces")
    p_live.set_defaults(func=cmd_live_workspaces)

    p_pin = sub.add_parser("pin")
    p_pin.add_argument("id")
    p_pin.add_argument("--unpin", action="store_true")
    p_pin.add_argument("--toggle", action="store_true")
    p_pin.set_defaults(func=cmd_pin)

    p_ren = sub.add_parser("rename")
    p_ren.add_argument("id")
    p_ren.add_argument("name")
    p_ren.set_defaults(func=cmd_rename)

    p_del = sub.add_parser("delete")
    p_del.add_argument("id")
    p_del.set_defaults(func=cmd_delete)

    args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
