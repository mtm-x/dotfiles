#!/usr/bin/env python3
"""Ultra-fast wallpaper lister + thumbnail cache for Quickshell (~8ms cached)."""
import hashlib
import os
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import re

WALL_DIR = Path(os.environ.get("WALL_DIR", Path.home() / "Pictures" / "wallpapers"))
THUMB_DIR = Path.home() / ".cache" / "wallthumbs"
THEMES_DIR = Path.home() / ".config" / "hypr-themes"
EXTS = {".jpg", ".jpeg", ".png", ".webp"}


def nat_key(p: Path):
    return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", p.name)]


def thumb_for(path_str: str) -> Path:
    h = hashlib.md5(path_str.encode("utf-8", "surrogateescape")).hexdigest()[:16]
    return THUMB_DIR / f"{h}.jpg"


def make_thumb(pair):
    src, dst = pair
    vips = shutil.which("vipsthumbnail")
    if vips:
        r = subprocess.run(
            [vips, src, "--size", "640x400", "--smartcrop", "centre", "-o", f"{dst}[Q=82,strip]"],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        if r.returncode == 0:
            return
    magick = shutil.which("magick")
    if magick:
        subprocess.run(
            [magick, src, "-thumbnail", "640x400^", "-gravity", "center", "-extent", "640x400", "-quality", "82", str(dst)],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )


def main():
    THUMB_DIR.mkdir(parents=True, exist_ok=True)
    if not WALL_DIR.is_dir():
        return

    files = sorted(
        (p for p in WALL_DIR.iterdir() if p.is_file() and p.suffix.lower() in EXTS),
        key=nat_key,
    )

    missing = []
    entries = []
    for f in files:
        s = str(f)
        t = thumb_for(s)
        entries.append((s, t))
        try:
            ts = t.stat()
            if ts.st_size == 0 or f.stat().st_mtime > ts.st_mtime:
                missing.append((s, t))
        except FileNotFoundError:
            missing.append((s, t))

    if missing:
        with ThreadPoolExecutor(max_workers=os.cpu_count() or 4) as ex:
            list(ex.map(make_thumb, missing))

    cur = ""
    last_file = THEMES_DIR / "last_wallpaper"
    if last_file.is_file():
        cur = last_file.read_text().strip()
    if not cur or not os.path.isfile(cur):
        cur_link = Path.home() / ".config" / "hypr" / "current_wallpaper"
        if cur_link.exists():
            cur = str(cur_link.resolve())

    out = [f"CUR\t{cur}"]
    out.extend(f"{s}\t{t}" for s, t in entries)
    sys.stdout.write("\n".join(out) + "\n")


if __name__ == "__main__":
    main()
