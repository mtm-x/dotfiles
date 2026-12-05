#!/usr/bin/env bash
# Launches the bespoke Quickshell Power Console (falls back to wlogout if Quickshell is unavailable).
set -euo pipefail

if command -v qs >/dev/null 2>&1; then
    if qs -c switcher ipc call power toggle >/dev/null 2>&1; then
        exit 0
    fi
fi

# Fallback to GTK wlogout only if Quickshell isn't running
if pgrep -x "wlogout" >/dev/null; then
    pkill -x "wlogout"
    exit 0
fi

read -r mon_w mon_h < <(
    hyprctl monitors -j 2>/dev/null \
    | jq -r '.[] | select(.focused) | "\((.width / .scale) | floor) \((.height / .scale) | floor)"' \
    | head -n 1
)
mon_w="${mon_w:-1920}"
mon_h="${mon_h:-1080}"

margin_x=$(( (mon_w - 560) / 2 ))
margin_y=$(( (mon_h - 370) / 2 ))
(( margin_x < 40 )) && margin_x=40
(( margin_y < 40 )) && margin_y=40

wlogout -b 3 -c 18 -r 18 -L "$margin_x" -R "$margin_x" -T "$margin_y" -B "$margin_y" \
    --layout "$HOME/.config/wlogout/layout_custom" \
    --css "$HOME/.config/wlogout/style_custom.css" \
    --protocol layer-shell
