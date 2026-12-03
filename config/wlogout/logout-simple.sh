#!/usr/bin/env bash
set -euo pipefail

if pgrep -x "wlogout" >/dev/null; then
    pkill -x "wlogout"
    exit 0
fi

# Compute clean centered margins for the focused monitor (works on 1080p, 1200p, scaled 4K)
read -r mon_w mon_h < <(
    hyprctl monitors -j 2>/dev/null \
    | jq -r '.[] | select(.focused) | "\((.width / .scale) | floor) \((.height / .scale) | floor)"' \
    | head -n 1
)
mon_w="${mon_w:-1920}"
mon_h="${mon_h:-1080}"

# Target strip size: ~960px wide x ~170px tall (6 sleek tiles in one row)
margin_x=$(( (mon_w - 960) / 2 ))
margin_y=$(( (mon_h - 170) / 2 ))
(( margin_x < 40 )) && margin_x=40
(( margin_y < 40 )) && margin_y=40

wlogout \
    -b 6 \
    -c 14 \
    -r 0 \
    -L "$margin_x" \
    -R "$margin_x" \
    -T "$margin_y" \
    -B "$margin_y" \
    --layout "$HOME/.config/wlogout/layout_custom" \
    --css "$HOME/.config/wlogout/style_custom.css" \
    --protocol layer-shell
