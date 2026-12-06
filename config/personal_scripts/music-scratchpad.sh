#!/usr/bin/env bash
# Toggle dedicated cliamp TUI scratchpad (special:music)
set -euo pipefail

if hyprctl clients -j | jq -e '.[] | select(.class == "cliamp-scratchpad")' >/dev/null 2>&1; then
    hyprctl dispatch togglespecialworkspace music >/dev/null 2>&1
    exit 0
fi

# Stop any stale headless cliamp daemon so the TUI owns MPRIS + socket cleanly
pkill -f "[c]liamp.*--daemon" >/dev/null 2>&1 || true
sleep 0.1

hyprctl dispatch togglespecialworkspace music >/dev/null 2>&1 || true
setsid -f kitty --class cliamp-scratchpad -e cliamp --sample-rate 48000 >/dev/null 2>&1
