#!/usr/bin/env bash

# ============================================================
# Hyprland Show Desktop
#
# $mainMod + Shift + D
#
# First press:
#   Hide all normal windows on all workspaces/monitors.
#
# Second press:
#   Restore all windows to their original workspace AND
#   restore each workspace to its original monitor.
#
# Requirements:
#   - hyprctl
#   - jq
# ============================================================

set -u

STATE_DIR="${XDG_RUNTIME_DIR:-/tmp}/hyprland-show-desktop"

WINDOW_STATE="$STATE_DIR/windows"
WORKSPACE_STATE="$STATE_DIR/workspaces"
ACTIVE_STATE="$STATE_DIR/active"
FOCUSED_MONITOR_STATE="$STATE_DIR/focused-monitor"

SPECIAL_WORKSPACE="special:desktop"

mkdir -p "$STATE_DIR"


# ============================================================
# RESTORE
# ============================================================

if [[ -s "$WINDOW_STATE" ]]; then

    # --------------------------------------------------------
    # 1. Restore each workspace to its original monitor
    # --------------------------------------------------------

    if [[ -s "$WORKSPACE_STATE" ]]; then
        while IFS=$'\t' read -r workspace monitor; do

            [[ -z "$workspace" ]] && continue
            [[ -z "$monitor" ]] && continue

            hyprctl eval "hl.dispatch(hl.dsp.workspace.move({ workspace = $workspace, monitor = '$monitor' }))" >/dev/null

        done < "$WORKSPACE_STATE"
    fi


    # --------------------------------------------------------
    # 2. Restore windows to their original workspaces
    # --------------------------------------------------------

    while IFS=$'\t' read -r address workspace; do

        [[ -z "$address" ]] && continue
        [[ -z "$workspace" ]] && continue

        hyprctl eval "hl.dispatch(hl.dsp.window.move({ workspace = $workspace, window = 'address:$address', follow = false }))" >/dev/null

    done < "$WINDOW_STATE"


    # --------------------------------------------------------
    # 3. Restore the active workspace on each monitor
    # --------------------------------------------------------

    if [[ -s "$ACTIVE_STATE" ]]; then
        while IFS=$'\t' read -r monitor workspace; do

            [[ -z "$monitor" ]] && continue
            [[ -z "$workspace" ]] && continue

            hyprctl eval "hl.dispatch(hl.dsp.focus({ monitor = '$monitor' }))" >/dev/null
            hyprctl eval "hl.dispatch(hl.dsp.focus({ workspace = $workspace }))" >/dev/null

        done < "$ACTIVE_STATE"
    fi


    # --------------------------------------------------------
    # 4. Restore which monitor had keyboard focus
    # --------------------------------------------------------

    if [[ -s "$FOCUSED_MONITOR_STATE" ]]; then

        FOCUSED_MONITOR=$(cat "$FOCUSED_MONITOR_STATE")

        if [[ -n "$FOCUSED_MONITOR" ]]; then
            hyprctl eval "hl.dispatch(hl.dsp.focus({ monitor = '$FOCUSED_MONITOR' }))" >/dev/null
        fi

    fi


    # --------------------------------------------------------
    # 5. Clean up state
    # --------------------------------------------------------

    rm -f \
        "$WINDOW_STATE" \
        "$WORKSPACE_STATE" \
        "$ACTIVE_STATE" \
        "$FOCUSED_MONITOR_STATE"

    exit 0
fi


# ============================================================
# SAVE CURRENT STATE
# ============================================================


# ------------------------------------------------------------
# 1. Save workspace -> monitor mapping
#
# Example:
#   1    eDP-1
#   4    DP-1
# ------------------------------------------------------------

hyprctl workspaces -j | jq -r '
    .[]
    | select(.id > 0)
    | [.id, .monitor]
    | @tsv
' > "$WORKSPACE_STATE"


# ------------------------------------------------------------
# 2. Save active workspace on every monitor
#
# Example:
#   eDP-1   1
#   DP-1    4
# ------------------------------------------------------------

hyprctl monitors -j | jq -r '
    .[]
    | [.name, .activeWorkspace.id]
    | @tsv
' > "$ACTIVE_STATE"


# ------------------------------------------------------------
# 3. Save currently focused monitor
# ------------------------------------------------------------

hyprctl monitors -j | jq -r '
    .[]
    | select(.focused == true)
    | .name
' | head -n 1 > "$FOCUSED_MONITOR_STATE"


# ------------------------------------------------------------
# 4. Find all normal-workspace windows
#
# We exclude:
#   - special workspaces
#   - pinned windows
# ------------------------------------------------------------

mapfile -t WINDOWS < <(
    hyprctl clients -j | jq -r '
        .[]
        | select(.workspace.id > 0)
        | select(.pinned == false)
        | [.address, .workspace.id]
        | @tsv
    '
)


# ------------------------------------------------------------
# 5. Nothing to hide
# ------------------------------------------------------------

if ((${#WINDOWS[@]} == 0)); then

    rm -f \
        "$WINDOW_STATE" \
        "$WORKSPACE_STATE" \
        "$ACTIVE_STATE" \
        "$FOCUSED_MONITOR_STATE"

    exit 0
fi


# ------------------------------------------------------------
# 6. Save window -> workspace mapping
# ------------------------------------------------------------

: > "$WINDOW_STATE"


# ------------------------------------------------------------
# 7. Move every window to the special workspace
# ------------------------------------------------------------

for WINDOW in "${WINDOWS[@]}"; do

    ADDRESS="${WINDOW%%$'\t'*}"
    WORKSPACE="${WINDOW#*$'\t'}"

    # Save original workspace.
    printf '%s\t%s\n' \
        "$ADDRESS" \
        "$WORKSPACE" >> "$WINDOW_STATE"

    # Hide window.
    hyprctl eval "hl.dispatch(hl.dsp.window.move({ workspace = '$SPECIAL_WORKSPACE', window = 'address:$ADDRESS', follow = false }))" >/dev/null

done

exit 0
