#!/usr/bin/env bash
# Launches the selected power menu style:
#   capsule -> Quickshell minimal kinetic accordion pill
#   classic -> Original 6-tile horizontal GTK wlogout strip
set -euo pipefail

STYLE="capsule"
if [[ -f "$HOME/.config/hypr-themes/power_style" ]]; then
    STYLE="$(tr -d '[:space:]' < "$HOME/.config/hypr-themes/power_style")"
fi

if [[ "$STYLE" == "capsule" ]] && command -v qs >/dev/null 2>&1; then
    if qs -c switcher ipc call power toggle >/dev/null 2>&1; then
        exit 0
    fi
fi

# Classic: original 6-tile horizontal wlogout strip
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

margin_x=$(( (mon_w - 960) / 2 ))
margin_y=$(( (mon_h - 170) / 2 ))
(( margin_x < 40 )) && margin_x=40
(( margin_y < 40 )) && margin_y=40

LAYOUT="$HOME/.config/wlogout/layout_custom"
CSS="$HOME/.config/wlogout/style_custom.css"
[[ -f "$LAYOUT" ]] || LAYOUT="$HOME/.config/hypr-themes/sumi-ink/wlogout-layout"
[[ -f "$CSS" ]]    || CSS="$HOME/.config/hypr-themes/sumi-ink/wlogout-style.css"

wlogout \
    -b 6 \
    -c 14 \
    -r 0 \
    -L "$margin_x" \
    -R "$margin_x" \
    -T "$margin_y" \
    -B "$margin_y" \
    --layout "$LAYOUT" \
    --css "$CSS" \
    --protocol layer-shell
