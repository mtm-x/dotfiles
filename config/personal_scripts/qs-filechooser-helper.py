#!/usr/bin/env python3
"""Helper CLI for Quickshell QML FileChooser (directory listing, previews, mkdir, portal response)."""

import datetime
import fnmatch
import json
import mimetypes
import os
import socket
import sys
from pathlib import Path

UID = os.getuid()
RUNTIME_DIR = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{UID}"
SOCK_PATH = os.path.join(RUNTIME_DIR, "qs-filechooser.sock")
STATE_DIR = os.path.expanduser("~/.config/hypr-themes")
LAST_DIR_FILE = os.path.join(STATE_DIR, "filechooser_last_dir")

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


def human_size(n: int) -> str:
    if n < 1024:
        return f"{n} B"
    val = float(n)
    for unit in ("KB", "MB", "GB", "TB"):
        val /= 1024.0
        if val < 1024.0 or unit == "TB":
            return f"{val:.1f} {unit}" if val < 100 else f"{val:.0f} {unit}"
    return f"{n} B"


def human_mtime(ts: float) -> str:
    try:
        dt = datetime.datetime.fromtimestamp(ts)
        now = datetime.datetime.now()
        if dt.date() == now.date():
            return dt.strftime("Today %H:%M")
        if dt.year == now.year:
            return dt.strftime("%b %d %H:%M")
        return dt.strftime("%Y-%m-%d")
    except Exception:
        return ""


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
        if not pat or pat == "*" or pat == "*/*" or pat == "*.*":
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


def classify(name: str, is_dir: bool, is_link: bool):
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


def cmd_list(args: list[str]) -> None:
    raw_dir = args[0] if len(args) > 0 and args[0] else os.path.expanduser("~")
    show_hidden = (args[1] == "1") if len(args) > 1 else False
    sort_by = args[2] if len(args) > 2 else "name"
    sort_desc = (args[3] == "1") if len(args) > 3 else False
    dirs_only = (args[4] == "1") if len(args) > 4 else False
    filt = None
    if len(args) > 5 and args[5]:
        try:
            filt = json.loads(args[5])
        except Exception:
            filt = None

    target = os.path.abspath(os.path.expanduser(raw_dir))
    if not os.path.isdir(target):
        target = os.path.expanduser("~")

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
                    st = de.stat(follow_symlinks=True)
                    size = 0 if is_dir else st.st_size
                    mtime = st.st_mtime
                except OSError:
                    continue
                kind, is_img, is_text = classify(name, is_dir, is_link)
                ext = Path(name).suffix.lower().lstrip(".") if not is_dir else ""
                entries.append({
                    "name": name,
                    "path": os.path.join(target, name),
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
                })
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
    if parent == target:
        parent = ""

    # Persist last visited directory
    try:
        os.makedirs(STATE_DIR, exist_ok=True)
        with open(LAST_DIR_FILE, "w", encoding="utf-8") as fh:
            fh.write(target + "\n")
    except OSError:
        pass

    print(json.dumps({
        "dir": target,
        "parent": parent,
        "error": error_msg,
        "entries": dirs + files,
    }, ensure_ascii=False))


def cmd_places() -> None:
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
            places.append({"label": label, "icon": icon, "path": real})

    # Include removable drives mounted under /run/media/$USER
    user = os.environ.get("USER", "")
    media_root = os.path.join("/run/media", user)
    if user and os.path.isdir(media_root):
        try:
            for de in sorted(os.scandir(media_root), key=lambda d: d.name.lower()):
                if de.is_dir():
                    real = os.path.abspath(de.path)
                    if real not in seen:
                        seen.add(real)
                        places.append({"label": de.name, "icon": "󰕓", "path": real})
        except OSError:
            pass

    print(json.dumps({"places": places}, ensure_ascii=False))


def cmd_mkdir(args: list[str]) -> None:
    if len(args) < 2:
        print(json.dumps({"ok": False, "error": "Missing arguments"}))
        return
    parent, name = args[0], args[1].strip()
    if not name or "/" in name or name in {".", ".."}:
        print(json.dumps({"ok": False, "error": "Invalid folder name"}))
        return
    target = os.path.join(parent, name)
    try:
        os.makedirs(target, exist_ok=False)
        print(json.dumps({"ok": True, "path": target}))
    except OSError as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))


def cmd_preview(args: list[str]) -> None:
    if not args:
        print(json.dumps({"ok": False}))
        return
    path = args[0]
    try:
        st = os.stat(path)
        if not os.path.isfile(path) or st.st_size > 2 * 1024 * 1024:
            print(json.dumps({"ok": False}))
            return
        with open(path, "rb") as fh:
            raw = fh.read(3072)
        if b"\x00" in raw:
            print(json.dumps({"ok": False}))
            return
        text = raw.decode("utf-8", errors="replace")
        lines = text.splitlines()[:28]
        print(json.dumps({"ok": True, "text": "\n".join(lines)}, ensure_ascii=False))
    except OSError:
        print(json.dumps({"ok": False}))


def cmd_respond(args: list[str]) -> None:
    if len(args) < 3:
        sys.exit(1)
    req_id = args[0]
    status = int(args[1])
    paths = json.loads(args[2]) if args[2] else []
    filter_idx = int(args[3]) if len(args) > 3 and args[3] != "" else -1

    payload = json.dumps({
        "id": req_id,
        "status": status,
        "paths": paths,
        "filter_idx": filter_idx,
    }, ensure_ascii=False).encode("utf-8")

    # Send instantaneously to portal daemon Unix socket
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(2.0)
            s.connect(SOCK_PATH)
            s.sendall(payload)
    except OSError as exc:
        print(f"socket error: {exc}", file=sys.stderr)


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit(1)
    cmd = sys.argv[1]
    rest = sys.argv[2:]
    if cmd == "list":
        cmd_list(rest)
    elif cmd == "places":
        cmd_places()
    elif cmd == "mkdir":
        cmd_mkdir(rest)
    elif cmd == "preview":
        cmd_preview(rest)
    elif cmd == "respond":
        cmd_respond(rest)
    else:
        sys.exit(1)


if __name__ == "__main__":
    main()
