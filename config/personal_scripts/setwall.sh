#!/usr/bin/env bash
# Standalone single-wallpaper setter for all monitors (swww)
# Usage: setwall.sh /path/to/wallpaper.jpg
#        setwall.sh --restore   (reapplies saved ~/.config/hypr/current_wallpaper)

set -euo pipefail

CURRENT_LINK="$HOME/.config/hypr/current_wallpaper"
LAUNCHER_BANNER="$HOME/.config/hypr-themes/launcher_banner.jpg"

if [[ "${1:-}" == "--restore" ]]; then
    if [[ ! -f "$CURRENT_LINK" ]]; then
        echo "No saved wallpaper at $CURRENT_LINK" >&2
        exit 0
    fi
    WALLPAPER="$(realpath "$CURRENT_LINK")"
else
    WALLPAPER="${1:-}"
    if [[ -z "$WALLPAPER" || ! -f "$WALLPAPER" ]]; then
        echo "Usage: $0 /path/to/wallpaper | --restore" >&2
        exit 1
    fi
    WALLPAPER="$(realpath "$WALLPAPER")"
    ln -sf "$WALLPAPER" "$CURRENT_LINK"
fi

# Pre-scale tiny fast launcher banner (~35 KB) so launcher opens instantly
if command -v vipsthumbnail >/dev/null 2>&1; then
    (
        TMP_BANNER="${LAUNCHER_BANNER%.jpg}.tmp.jpg"
        if vipsthumbnail "$WALLPAPER" --size 960x540 -o "${TMP_BANNER}[Q=84,strip]" >/dev/null 2>&1; then
            mv -f "$TMP_BANNER" "$LAUNCHER_BANNER"
        else
            ln -sf "$CURRENT_LINK" "$LAUNCHER_BANNER"
        fi
        qs -c switcher ipc call launcher syncWall >/dev/null 2>&1 || true
    ) &
else
    ln -sf "$CURRENT_LINK" "$LAUNCHER_BANNER"
    qs -c switcher ipc call launcher syncWall >/dev/null 2>&1 || true
fi

if ! command -v swww &>/dev/null; then
    echo "swww not found" >&2
    exit 1
fi

if ! swww query &>/dev/null; then
    swww-daemon &
    disown
    sleep 0.4
fi

# Apply the same wallpaper cleanly to all connected monitors
swww img "$WALLPAPER" --transition-type fade --transition-duration 0.8
echo "Wallpaper set on all monitors: $WALLPAPER"
