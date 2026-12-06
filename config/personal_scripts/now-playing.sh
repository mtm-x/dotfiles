#!/usr/bin/env bash
# Fast single-line now-playing text for hyprlock (works with cliamp, Zen, any MPRIS player)
set -euo pipefail

command -v playerctl >/dev/null 2>&1 || exit 0

chosen_st=""
chosen_title=""
chosen_artist=""

while IFS=$'\t' read -r st title artist; do
    [[ -n "${title:-}" ]] || continue
    if [[ "$st" == "Playing" ]]; then
        chosen_st="$st"
        chosen_title="$title"
        chosen_artist="${artist:-}"
        break
    elif [[ -z "$chosen_st" && "$st" == "Paused" ]]; then
        chosen_st="$st"
        chosen_title="$title"
        chosen_artist="${artist:-}"
    fi
done < <(playerctl -a metadata --format $'{{status}}\t{{title}}\t{{artist}}' 2>/dev/null || true)

[[ -n "$chosen_title" ]] || exit 0

icon="‖"
[[ "$chosen_st" == "Playing" ]] && icon="♪"

label="$chosen_title"
[[ -n "$chosen_artist" ]] && label="$chosen_title — $chosen_artist"
if (( ${#label} > 54 )); then
    label="${label:0:53}…"
fi

printf '%s  %s\n' "$icon" "$label"
