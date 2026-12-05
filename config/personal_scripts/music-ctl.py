#!/usr/bin/env python3
"""Lightweight controller for cliamp --daemon + YouTube Music search/playlists + hyprlock."""

import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

CFG_DIR = Path.home() / ".config" / "cliamp"
SOCK_PATH = CFG_DIR / "cliamp.sock"
CACHE_PATH = CFG_DIR / "ytmusic_cache.json"

YT_ID_RE = re.compile(r"(?:v=|youtu\.be/|/embed/|/shorts/)([A-Za-z0-9_-]{11})")


def yt_thumb(url: str) -> str:
    if not url:
        return ""
    m = YT_ID_RE.search(url)
    if m:
        return f"https://i.ytimg.com/vi/{m.group(1)}/hqdefault.jpg"
    return ""


def run(cmd, timeout=20):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return p.returncode, p.stdout.strip(), p.stderr.strip()
    except Exception as e:
        return 1, "", str(e)


def daemon_alive() -> bool:
    rc, out, _ = run(["cliamp", "remote", "state"], timeout=2)
    return rc == 0 and out.startswith("{")


def ensure_daemon() -> bool:
    if daemon_alive():
        return True
    try:
        subprocess.Popen(
            ["cliamp", "--daemon", "--provider", "ytmusic", "--expand-playlist"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            stdin=subprocess.DEVNULL,
            start_new_session=True,
        )
    except Exception:
        return False
    for _ in range(25):
        time.sleep(0.1)
        if daemon_alive():
            return True
    return False


def remote_call(op: str, params=None, wait=True, timeout=25):
    cmd = ["cliamp", "remote", "call"]
    if wait:
        cmd.append("--wait")
    if params is not None:
        cmd.extend(["--params", json.dumps(params)])
    cmd.append(op)
    rc, out, err = run(cmd, timeout=timeout)
    if rc == 0 and out.startswith("{"):
        try:
            return True, json.loads(out), ""
        except Exception as e:
            return False, None, str(e)
    return False, None, err or out


def cmd_status():
    if not daemon_alive():
        print(json.dumps({"daemon": False, "state": "stopped", "queue": []}))
        return

    ok, data, _ = remote_call("queue.list", {"offset": 0, "limit": 200}, wait=True, timeout=4)
    if not ok or not data:
        rc, out, _ = run(["cliamp", "remote", "state"], timeout=3)
        if rc != 0:
            print(json.dumps({"daemon": False, "state": "stopped", "queue": []}))
            return
        data = json.loads(out)

    snap = data.get("snapshot") or {}
    job_res = (data.get("job") or {}).get("result") or {}
    raw_tracks = job_res.get("tracks") or []

    queue = []
    for idx, t in enumerate(raw_tracks):
        path = t.get("path") or ""
        queue.append({
            "index": idx,
            "title": t.get("title") or Path(path).stem or "Untitled",
            "artist": t.get("artist") or "",
            "path": path,
            "duration_secs": int(t.get("duration_secs") or 0),
            "art": t.get("album_art_url") or yt_thumb(path),
        })

    cur = snap.get("track") or snap.get("logical_track") or None
    track_obj = None
    if cur:
        path = cur.get("path") or ""
        track_obj = {
            "title": cur.get("title") or "Untitled",
            "artist": cur.get("artist") or "",
            "path": path,
            "duration_secs": int(cur.get("duration_secs") or snap.get("duration") or 0),
            "art": cur.get("album_art_url") or yt_thumb(path),
        }

    out = {
        "daemon": True,
        "state": snap.get("state") or "stopped",
        "track": track_obj,
        "position": float(snap.get("position") or 0.0),
        "duration": float(snap.get("duration") or (track_obj["duration_secs"] if track_obj else 0)),
        "seekable": bool(snap.get("seekable", False)),
        "index": int(snap.get("index", -1)),
        "total": int(snap.get("total", len(queue))),
        "shuffle": bool(snap.get("shuffle", False)),
        "repeat": snap.get("repeat") or "Off",
        "volume": float(snap.get("volume", 0.0)),
        "eq_preset": snap.get("eq_preset") or "Flat",
        "queue": queue,
    }
    print(json.dumps(out))


def cmd_playlists():
    ensure_daemon()
    ok, data, err = remote_call(
        "provider.playlists",
        {"provider": "ytmusic", "offset": 0, "limit": 60},
        wait=True,
        timeout=10,
    )
    if ok and data:
        res = (data.get("job") or {}).get("result") or {}
        pls = res.get("playlists") or []
        items = []
        for p in pls:
            items.append({
                "id": p.get("id") or p.get("name") or "",
                "name": p.get("name") or p.get("title") or "Playlist",
                "track_count": int(p.get("track_count") or p.get("count") or 0),
            })
        print(json.dumps({"ok": True, "live": True, "needs_auth": False, "playlists": items}))
        return

    needs_auth = "sign-in" in (err or "").lower() or "auth" in (err or "").lower()
    items = []
    if CACHE_PATH.exists():
        try:
            cache = json.loads(CACHE_PATH.read_text())
            for p in cache.get("playlists") or []:
                items.append({
                    "id": p.get("id") or "",
                    "name": p.get("name") or "Playlist",
                    "track_count": int(p.get("track_count") or 0),
                })
        except Exception:
            pass
    print(json.dumps({"ok": True, "live": False, "needs_auth": needs_auth, "playlists": items}))


def cmd_playlist_tracks(pl_id: str, limit: int = 150):
    if not ensure_daemon():
        print(json.dumps({"ok": False, "tracks": []}))
        return
    ok, data, _ = remote_call(
        "provider.tracks",
        {"provider": "ytmusic", "playlist": pl_id, "offset": 0, "limit": limit},
        wait=True,
        timeout=15,
    )
    tracks = []
    if ok and data:
        res = (data.get("job") or {}).get("result") or {}
        for idx, t in enumerate(res.get("tracks") or []):
            path = t.get("path") or ""
            tracks.append({
                "index": int(t.get("index", idx)),
                "title": t.get("title") or "Untitled",
                "artist": t.get("artist") or "",
                "path": path,
                "duration_secs": int(t.get("duration_secs") or 0),
                "art": t.get("album_art_url") or yt_thumb(path),
            })
        print(json.dumps({"ok": True, "total": int(res.get("total", len(tracks))), "tracks": tracks}))
        return
    print(json.dumps({"ok": False, "tracks": []}))


def cmd_play_playlist_track(pl_id: str, index: int):
    if not ensure_daemon():
        print(json.dumps({"ok": False}))
        return
    ok, _, _ = remote_call(
        "provider.load",
        {"provider": "ytmusic", "playlist": pl_id},
        wait=True,
        timeout=15,
    )
    if ok:
        if index > 0:
            remote_call("queue.play", {"index": index}, wait=True, timeout=15)
        else:
            remote_call("play", wait=True, timeout=10)
        print(json.dumps({"ok": True}))
        return
    print(json.dumps({"ok": False}))


def cmd_load_playlist(pl_id: str):
    if not ensure_daemon():
        print(json.dumps({"ok": False, "error": "daemon failed to start"}))
        return

    # 1. Try native cliamp provider.load first (works when OAuth is valid)
    ok, _, _ = remote_call(
        "provider.load",
        {"provider": "ytmusic", "playlist": pl_id},
        wait=True,
        timeout=15,
    )
    if ok:
        remote_call("play", wait=False)
        print(json.dumps({"ok": True, "source": "live"}))
        return

    # 2. Fallback: load tracks from ytmusic_cache.json if cached, else yt-dlp flat-playlist
    tracks = []
    if CACHE_PATH.exists():
        try:
            cache = json.loads(CACHE_PATH.read_text())
            entry = (cache.get("tracks") or {}).get(pl_id)
            if isinstance(entry, dict):
                for t in entry.get("items") or []:
                    path = t.get("Path") or ""
                    if path:
                        tracks.append({
                            "title": t.get("Title") or "Untitled",
                            "artist": t.get("Artist") or "",
                            "path": path,
                            "duration_secs": int(t.get("DurationSecs") or 0),
                            "stream": True,
                        })
        except Exception:
            pass

    if not tracks:
        url = f"https://music.youtube.com/playlist?list={pl_id}"
        rc, out, err = run(
            ["yt-dlp", "--flat-playlist", "--dump-single-json", "--no-warnings", "--playlist-end", "40", url],
            timeout=20,
        )
        if rc == 0 and out.startswith("{"):
            try:
                d = json.loads(out)
                for e in d.get("entries") or []:
                    vid = e.get("id")
                    if not vid:
                        continue
                    tracks.append({
                        "title": e.get("title") or "Untitled",
                        "artist": e.get("uploader") or e.get("channel") or "",
                        "path": f"https://music.youtube.com/watch?v={vid}",
                        "duration_secs": int(e.get("duration") or 0),
                        "stream": True,
                    })
            except Exception:
                pass

    if not tracks:
        print(json.dumps({"ok": False, "error": "Playlist unavailable (private or expired sign-in)"}))
        return

    remote_call("queue.clear", wait=True, timeout=5)
    # Play first track immediately, queue remaining tracks via track.queue / url.load
    first = tracks[0]
    ok_play, _, _ = remote_call("track.play", {"track": first}, wait=True, timeout=25)
    if not ok_play:
        remote_call("url.load", {"path": first["path"], "play": True}, wait=True, timeout=25)

    for tr in tracks[1:]:
        remote_call("track.queue", {"track": tr}, wait=False, timeout=5)

    print(json.dumps({"ok": True, "source": "fallback", "count": len(tracks)}))


def cmd_search(query: str):
    q = query.strip()
    if not q:
        print(json.dumps({"ok": True, "results": []}))
        return
    rc, out, err = run(
        ["yt-dlp", "--flat-playlist", "--dump-single-json", "--no-warnings", f"ytsearch12:{q}"],
        timeout=15,
    )
    if rc != 0 or not out.startswith("{"):
        print(json.dumps({"ok": False, "error": err or "Search failed", "results": []}))
        return
    try:
        d = json.loads(out)
        results = []
        for e in d.get("entries") or []:
            vid = e.get("id")
            if not vid:
                continue
            url = f"https://music.youtube.com/watch?v={vid}"
            results.append({
                "id": vid,
                "title": e.get("title") or "Untitled",
                "artist": e.get("uploader") or e.get("channel") or "",
                "duration_secs": int(e.get("duration") or 0),
                "path": url,
                "art": f"https://i.ytimg.com/vi/{vid}/hqdefault.jpg",
            })
        print(json.dumps({"ok": True, "results": results}))
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e), "results": []}))


def cmd_play_url(url: str, title: str = "", artist: str = "", dur: int = 0, play_now: bool = True):
    if not ensure_daemon():
        print(json.dumps({"ok": False, "error": "daemon failed"}))
        return
    if play_now:
        ok, _, _ = remote_call(
            "track.play",
            {"track": {"title": title or "Track", "artist": artist, "path": url, "duration_secs": dur, "stream": True}},
            wait=True,
            timeout=25,
        )
        if not ok:
            ok, _, _ = remote_call("url.load", {"path": url, "play": True}, wait=True, timeout=25)
    else:
        ok, _, _ = remote_call(
            "track.queue",
            {"track": {"title": title or "Track", "artist": artist, "path": url, "duration_secs": dur, "stream": True}},
            wait=True,
            timeout=10,
        )
        if not ok:
            ok, _, _ = remote_call("url.load", {"path": url, "play": False}, wait=True, timeout=25)
    print(json.dumps({"ok": ok}))


def cmd_action(act: str, arg: str = ""):
    if act == "ensure":
        print(json.dumps({"ok": ensure_daemon()}))
        return
    if act == "stop-daemon":
        run(["pkill", "-x", "cliamp"], timeout=3)
        print(json.dumps({"ok": True}))
        return

    if not ensure_daemon():
        print(json.dumps({"ok": False}))
        return

    if act in ("play", "pause", "toggle", "next", "prev", "stop"):
        remote_call(act, wait=True, timeout=5)
    elif act == "seek":
        remote_call("seek.absolute", {"value": float(arg)}, wait=True, timeout=5)
    elif act == "volume":
        remote_call("volume", {"value": float(arg)}, wait=True, timeout=5)
    elif act == "shuffle":
        run(["cliamp", "shuffle", "toggle"], timeout=3)
    elif act == "repeat":
        run(["cliamp", "repeat", "cycle"], timeout=3)
    elif act == "eq":
        run(["cliamp", "eq", arg or "Flat"], timeout=3)
    elif act == "queue-play":
        remote_call("queue.play", {"index": int(arg)}, wait=True, timeout=15)
    elif act == "queue-remove":
        remote_call("queue.remove", {"index": int(arg)}, wait=True, timeout=5)
    elif act == "queue-clear":
        remote_call("queue.clear", wait=True, timeout=5)
    print(json.dumps({"ok": True}))


def cmd_now_playing():
    """Ultra-fast single-line status for hyprlock (works for cliamp + Zen/any MPRIS player)."""
    rc, out, _ = run(["playerctl", "-a", "metadata", "--format", "{{status}}\t{{title}}\t{{artist}}"], timeout=1)
    if rc != 0 or not out:
        return
    chosen = None
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) < 2:
            continue
        st, title = parts[0].strip(), parts[1].strip()
        artist = parts[2].strip() if len(parts) > 2 else ""
        if not title:
            continue
        if st == "Playing":
            chosen = (st, title, artist)
            break
        if chosen is None and st == "Paused":
            chosen = (st, title, artist)
    if not chosen:
        return
    st, title, artist = chosen
    icon = "♪" if st == "Playing" else "‖"
    label = f"{title} — {artist}" if artist else title
    if len(label) > 54:
        label = label[:53] + "…"
    print(f"{icon}  {label}")


def main():
    if len(sys.argv) < 2:
        sys.exit(1)
    cmd = sys.argv[1]
    if cmd == "status":
        cmd_status()
    elif cmd == "playlists":
        cmd_playlists()
    elif cmd == "playlist-tracks" and len(sys.argv) >= 3:
        lim = int(sys.argv[3]) if len(sys.argv) > 3 and sys.argv[3].isdigit() else 150
        cmd_playlist_tracks(sys.argv[2], lim)
    elif cmd == "play-playlist-track" and len(sys.argv) >= 4:
        cmd_play_playlist_track(sys.argv[2], int(sys.argv[3]))
    elif cmd == "load-playlist" and len(sys.argv) >= 3:
        cmd_load_playlist(sys.argv[2])
    elif cmd == "search":
        cmd_search(" ".join(sys.argv[2:]))
    elif cmd == "play-url" and len(sys.argv) >= 3:
        title = sys.argv[3] if len(sys.argv) > 3 else ""
        artist = sys.argv[4] if len(sys.argv) > 4 else ""
        dur = int(sys.argv[5]) if len(sys.argv) > 5 and sys.argv[5].isdigit() else 0
        cmd_play_url(sys.argv[2], title, artist, dur, play_now=True)
    elif cmd == "queue-url" and len(sys.argv) >= 3:
        title = sys.argv[3] if len(sys.argv) > 3 else ""
        artist = sys.argv[4] if len(sys.argv) > 4 else ""
        dur = int(sys.argv[5]) if len(sys.argv) > 5 and sys.argv[5].isdigit() else 0
        cmd_play_url(sys.argv[2], title, artist, dur, play_now=False)
    elif cmd == "now-playing":
        cmd_now_playing()
    else:
        arg = sys.argv[2] if len(sys.argv) > 2 else ""
        cmd_action(cmd, arg)


if __name__ == "__main__":
    main()
