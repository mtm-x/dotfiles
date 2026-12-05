#!/usr/bin/env bash
# Hyprland Desktop Theme Switcher
# Synchronizes: Hyprland, Waybar / Quickshell KintsugiBar, Quickshell NotifyCenter,
# Rofi, Wlogout, Hyprlock, Kitty, and theme wallpapers.
#
# Usage:
#   theme-switch.sh                         # Open Quickshell visual theme card deck
#   theme-switch.sh --menu                  # Open Quickshell visual theme card deck
#   theme-switch.sh --toggle                # Cycle to the next theme immediately
#   theme-switch.sh --notify-toggle         # Toggle Quickshell notification drawer
#   theme-switch.sh --bar-toggle            # Toggle Waybar (or Kintsugi expanded deck)
#   theme-switch.sh --list                  # Print installed themes
#   theme-switch.sh --current               # Print active theme ID
#   theme-switch.sh <theme-id>              # Apply a specific theme with crossfade
#   theme-switch.sh <theme-id> --no-reload  # Update symlinks without restarting daemons

set -euo pipefail

THEMES_DIR="$HOME/.config/hypr-themes"
CURRENT_FILE="$THEMES_DIR/current"
SAVED_WALL_FILE="$THEMES_DIR/saved_wallpaper"
CURRENT_WALL_LINK="$HOME/.config/hypr/current_wallpaper"

get_current() {
    if [[ -f "$CURRENT_FILE" ]]; then
        tr -d '[:space:]' < "$CURRENT_FILE"
    else
        echo "sumi-ink"
    fi
}

list_theme_ids() {
    local dir id
    for preferred in sumi-ink monolith kintsugi; do
        if [[ -f "$THEMES_DIR/$preferred/meta.conf" ]]; then
            echo "$preferred"
        fi
    done
    for dir in "$THEMES_DIR"/*/; do
        [[ -f "${dir}meta.conf" ]] || continue
        id="$(basename "$dir")"
        if [[ "$id" != "sumi-ink" && "$id" != "monolith" && "$id" != "kintsugi" ]]; then
            echo "$id"
        fi
    done
}

load_meta() {
    local id="$1"
    THEME_ID="$id"
    THEME_NAME="$id"
    THEME_JP="✦"
    THEME_SUBTITLE=""
    THEME_ACCENT="#dc2626"
    THEME_SIGNAL="#dc2626"
    THEME_NOTIFY_COLOR="rgb(ece7df)"
    THEME_BAR="waybar"
    THEME_WALLPAPER=""
    # shellcheck disable=SC1090
    source "$THEMES_DIR/$id/meta.conf"
}

link_if_exists() {
    local src="$1" dst="$2"
    if [[ -f "$src" ]]; then
        mkdir -p "$(dirname "$dst")"
        ln -sfn "$src" "$dst"
    fi
}

qs_call() {
    command -v qs >/dev/null 2>&1 || return 0
    if ! qs -c switcher ipc call "$@" >/dev/null 2>&1; then
        qs kill -c switcher >/dev/null 2>&1 || pkill -x quickshell >/dev/null 2>&1 || true
        sleep 0.18
        setsid -f qs -c switcher -d >/dev/null 2>&1 || true
        sleep 0.48
        qs -c switcher ipc call "$@" >/dev/null 2>&1 || true
    fi
}

apply_wallpaper() {
    local target="$1"
    command -v swww >/dev/null 2>&1 || return 0
    [[ -f "$target" ]] || return 0
    if ! swww query >/dev/null 2>&1; then
        setsid -f swww-daemon >/dev/null 2>&1 || true
        sleep 0.35
    fi
    swww img "$target" --transition-type grow --transition-pos 0.5,0.5 --transition-duration 0.85 >/dev/null 2>&1 &
}

apply_theme() {
    local id="$1"
    local no_reload="${2:-false}"
    local tdir="$THEMES_DIR/$id"

    if [[ ! -f "$tdir/meta.conf" ]]; then
        echo "Theme not found: $id" >&2
        exit 1
    fi

    load_meta "$id"

    # 1. Atomically update all themed config symlinks
    link_if_exists "$tdir/hypr-theme.lua"      "$HOME/.config/hypr/theme.lua"
    link_if_exists "$tdir/waybar-config.jsonc" "$HOME/.config/waybar/config.jsonc"
    link_if_exists "$tdir/waybar-style.css"    "$HOME/.config/waybar/style.css"
    link_if_exists "$tdir/swaync-config.json"  "$HOME/.config/swaync/config.json"
    link_if_exists "$tdir/swaync-style.css"    "$HOME/.config/swaync/style.css"
    link_if_exists "$tdir/rofi-theme.rasi"     "$HOME/.config/rofi/theme.rasi"
    link_if_exists "$tdir/wlogout-layout"      "$HOME/.config/wlogout/layout_custom"
    link_if_exists "$tdir/wlogout-style.css"   "$HOME/.config/wlogout/style_custom.css"
    link_if_exists "$tdir/hyprlock.conf"       "$HOME/.config/hypr/hyprlock.conf"
    link_if_exists "$tdir/kitty-theme.conf"    "$HOME/.config/kitty/theme.conf"

    printf '%s\n' "$id" > "$CURRENT_FILE"

    if [[ "$no_reload" == "true" ]]; then
        echo "Linked theme: $THEME_NAME ($id)"
        return 0
    fi

    # 2. Ensure SwayNC stays stopped (Quickshell NotifyCenter handles all themes)
    systemctl --user stop swaync.service >/dev/null 2>&1 || true
    pkill -x swaync >/dev/null 2>&1 || true

    # 3. Trigger subtle crossfade & live-update Quickshell (NotifyCenter + KintsugiBar + Switcher + OSD)
    qs_call theme morph "$id" "$THEME_JP"
    sleep 0.14

    # 4. Close any open Rofi/Wlogout overlays so they reopen with the new skin
    pkill -x rofi >/dev/null 2>&1 || true
    pkill -x wlogout >/dev/null 2>&1 || true

    # 5. Reload Hyprland (smoothly animates borders, gaps, rounding & blur)
    if command -v hyprctl >/dev/null 2>&1; then
        hyprctl reload >/dev/null 2>&1 || true
    fi

    # 6. Hot-reload every open Kitty terminal window (0 extra RAM)
    pkill -SIGUSR1 -x kitty >/dev/null 2>&1 || true

    # 7. Bar management: Kintsugi runs native Quickshell bar (kills Waybar); others run Waybar
    if [[ "$THEME_BAR" == "quickshell" ]]; then
        pkill -x waybar >/dev/null 2>&1 || true
    else
        if command -v waybar >/dev/null 2>&1; then
            pkill -x waybar >/dev/null 2>&1 || true
            sleep 0.10
            setsid -f waybar >/dev/null 2>&1 || true
            (sleep 0.35 && qs -c switcher ipc call notify sync) >/dev/null 2>&1 &
        fi
    fi

    # 8. Theme wallpaper (smooth radial grow into bespoke Kintsugi wallpaper; auto-restores user wallpaper on other themes)
    if [[ -n "$THEME_WALLPAPER" && -f "$THEME_WALLPAPER" ]]; then
        if [[ -L "$CURRENT_WALL_LINK" ]]; then
            cur_real="$(realpath "$CURRENT_WALL_LINK" 2>/dev/null || true)"
            if [[ -n "$cur_real" && "$cur_real" != "$THEMES_DIR"/* ]]; then
                printf '%s\n' "$cur_real" > "$SAVED_WALL_FILE"
            fi
        fi
        apply_wallpaper "$THEME_WALLPAPER"
    elif [[ -f "$SAVED_WALL_FILE" ]]; then
        saved_wall="$(cat "$SAVED_WALL_FILE" 2>/dev/null || true)"
        if [[ -n "$saved_wall" && -f "$saved_wall" ]]; then
            apply_wallpaper "$saved_wall"
        fi
    fi
}

toggle_theme() {
    local current
    current="$(get_current)"
    mapfile -t themes < <(list_theme_ids)
    local count="${#themes[@]}"
    (( count == 0 )) && exit 1

    local next_idx=0 i
    for (( i = 0; i < count; i++ )); do
        if [[ "${themes[$i]}" == "$current" ]]; then
            next_idx=$(( (i + 1) % count ))
            break
        fi
    done

    apply_theme "${themes[$next_idx]}"
}

bar_toggle() {
    local current
    current="$(get_current)"
    if [[ "$current" == "kintsugi" ]]; then
        qs_call theme toggleBar
    else
        pkill -SIGUSR1 -x waybar || setsid -f waybar >/dev/null 2>&1
    fi
}

cmd="${1:-}"
case "$cmd" in
    ""|--menu)
        qs_call theme picker
        ;;
    --toggle)
        toggle_theme
        ;;
    --notify-toggle)
        qs_call notify toggle
        ;;
    --bar-toggle)
        bar_toggle
        ;;
    --current)
        get_current
        ;;
    --list)
        current="$(get_current)"
        while IFS= read -r id; do
            load_meta "$id"
            if [[ "$id" == "$current" ]]; then
                printf '* %-12s %s (%s) — %s\n' "$id" "$THEME_NAME" "$THEME_JP" "$THEME_SUBTITLE"
            else
                printf '  %-12s %s (%s) — %s\n' "$id" "$THEME_NAME" "$THEME_JP" "$THEME_SUBTITLE"
            fi
        done < <(list_theme_ids)
        ;;
    --help|-h)
        sed -n '2,15p' "$0"
        ;;
    *)
        no_reload="false"
        [[ "${2:-}" == "--no-reload" ]] && no_reload="true"
        apply_theme "$cmd" "$no_reload"
        ;;
esac
