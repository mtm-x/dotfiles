#!/usr/bin/env bash
# Instant toggle for dedicated cliamp TUI scratchpad (special:music)
# Auto-starts silently at Hyprland login; auto-respawns only if closed with q.
set -euo pipefail

if hyprctl clients -j | jq -e '.[] | select(.class == "cliamp-scratchpad")' >/dev/null 2>&1; then
    hyprctl eval 'hl.dispatch(hl.dsp.workspace.toggle_special("music"))' >/dev/null 2>&1
    exit 0
fi

pkill -f "[c]liamp.*--daemon" >/dev/null 2>&1 || true
setsid -f kitty --class cliamp-scratchpad -e cliamp --sample-rate 48000 >/dev/null 2>&1

# Wait briefly for the window to land on special:music, then reveal it
for _ in $(seq 1 20); do
    if hyprctl clients -j | jq -e '.[] | select(.class == "cliamp-scratchpad")' >/dev/null 2>&1; then
        break
    fi
    sleep 0.08
done

hyprctl eval 'hl.dispatch(hl.dsp.workspace.toggle_special("music"))' >/dev/null 2>&1
