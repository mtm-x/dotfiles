#!/usr/bin/env bash
# Standalone single-wallpaper setter for all monitors (swww)
# Usage: setwall.sh /path/to/wallpaper.jpg
#        setwall.sh --restore   (reapplies saved ~/.config/hypr/current_wallpaper)

set -euo pipefail

CURRENT_LINK="$HOME/.config/hypr/current_wallpaper"
ROFI_BANNER="$HOME/.config/rofi/banner.png"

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

# Keep Rofi launcher artwork synced with the active single wallpaper
ln -sf "$CURRENT_LINK" "$ROFI_BANNER"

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
