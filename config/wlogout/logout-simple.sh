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

theme="sumi-ink"
if [[ -f "$HOME/.config/hypr-themes/current" ]]; then
    theme="$(tr -d '[:space:]' < "$HOME/.config/hypr-themes/current")"
fi

if [[ "$theme" == "monolith" || "$theme" == "kintsugi" ]]; then
    # Theme 2 & 3: Compact centered 3x2 bento glass grid (~560x370)
    cols=3
    col_gap=18
    row_gap=18
    target_w=560
    target_h=370
else
    # Theme 1: Original 6-tile horizontal power strip (~960x170)
    cols=6
    col_gap=14
    row_gap=0
    target_w=960
    target_h=170
fi

margin_x=$(( (mon_w - target_w) / 2 ))
margin_y=$(( (mon_h - target_h) / 2 ))
(( margin_x < 40 )) && margin_x=40
(( margin_y < 40 )) && margin_y=40

wlogout \
    -b "$cols" \
    -c "$col_gap" \
    -r "$row_gap" \
    -L "$margin_x" \
    -R "$margin_x" \
    -T "$margin_y" \
    -B "$margin_y" \
    --layout "$HOME/.config/wlogout/layout_custom" \
    --css "$HOME/.config/wlogout/style_custom.css" \
    --protocol layer-shell
