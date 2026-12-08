#!/usr/bin/env bash
# Applies a wallpaper chosen in the Quickshell picker with a 120fps center-burst transition.
# Usage: wall-apply.sh /path/to/image
set -euo pipefail

WALL="${1:-}"
[[ -n "$WALL" && -f "$WALL" ]] || { echo "Usage: $0 /path/to/image" >&2; exit 1; }
WALL="$(realpath "$WALL")"

THEMES_DIR="$HOME/.config/hypr-themes"
CURRENT_LINK="$HOME/.config/hypr/current_wallpaper"
LAUNCHER_BANNER="$HOME/.config/hypr-themes/launcher_banner.jpg"

# Persist as the user's explicit choice (survives theme switches and reboots)
ln -sfn "$WALL" "$CURRENT_LINK"
printf '%s\n' "$WALL" > "$THEMES_DIR/saved_wallpaper"
printf '%s\n' "$WALL" > "$THEMES_DIR/last_wallpaper"

# Pre-scale tiny fast launcher banner (~35 KB) in background so launcher opens with zero lag
if command -v vipsthumbnail >/dev/null 2>&1; then
    (
        TMP_BANNER="${LAUNCHER_BANNER%.jpg}.tmp.jpg"
        if vipsthumbnail "$WALL" --size 960x540 -o "${TMP_BANNER}[Q=84,strip]" >/dev/null 2>&1; then
            mv -f "$TMP_BANNER" "$LAUNCHER_BANNER"
        else
            ln -sfn "$CURRENT_LINK" "$LAUNCHER_BANNER"
        fi
        qs -c switcher ipc call launcher syncWall >/dev/null 2>&1 || true
    ) &
else
    ln -sfn "$CURRENT_LINK" "$LAUNCHER_BANNER"
    qs -c switcher ipc call launcher syncWall >/dev/null 2>&1 || true
fi

if ! swww query >/dev/null 2>&1; then
    setsid -f swww-daemon >/dev/null 2>&1 || true
    sleep 0.35
fi

swww img "$WALL" \
    --transition-type grow \
    --transition-pos 0.5,0.5 \
    --transition-duration 0.65 \
    --transition-fps 120 \
    --transition-bezier 0.16,1,0.3,1 \
    --filter Bilinear \
    --resize crop
