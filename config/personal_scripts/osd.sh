#!/usr/bin/env bash
# Fast volume / mic / brightness helper with Quickshell OSD
set -euo pipefail

show_osd() {
    local kind="$1" val="$2" muted="$3" label="${4:-}"
    qs -c switcher ipc call osd display "$kind" "$val" "$muted" "$label" >/dev/null 2>&1 || true
}

get_audio() {
    local node="$1"
    local out val muted
    out="$(wpctl get-volume "$node")"
    # Output example: "Volume: 0.65" or "Volume: 0.65 [MUTED]"
    val="$(awk '{printf "%d", ($2 * 100) + 0.5}' <<< "$out")"
    if [[ "$out" == *"[MUTED]"* ]]; then
        muted="true"
    else
        muted="false"
    fi
    printf '%s %s\n' "$val" "$muted"
}

get_audio_label() {
    local node="$1"
    local desc
    desc="$(wpctl inspect "$node" 2>/dev/null | awk -F'"' '
        /node\.description = / { desc = $2 }
        /node\.nick = /        { nick = $2 }
        /media\.name = /       { media = $2 }
        END {
            if (desc != "") print desc;
            else if (nick != "") print nick;
            else print media;
        }
    ')"
    desc="${desc#Radeon High Definition Audio Controller }"
    desc="${desc#Ryzen HD Audio Controller }"
    desc="${desc#Built-in Audio }"
    desc="${desc% (Stereo)}"
    desc="${desc% Output}"
    printf '%s\n' "$desc"
}

case "${1:-}" in
    vol-up)
        wpctl set-mute @DEFAULT_AUDIO_SINK@ 0
        wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+
        read -r val muted < <(get_audio @DEFAULT_AUDIO_SINK@)
        label="$(get_audio_label @DEFAULT_AUDIO_SINK@)"
        show_osd volume "$val" "$muted" "$label"
        ;;
    vol-down)
        wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-
        read -r val muted < <(get_audio @DEFAULT_AUDIO_SINK@)
        label="$(get_audio_label @DEFAULT_AUDIO_SINK@)"
        show_osd volume "$val" "$muted" "$label"
        ;;
    vol-mute)
        wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
        read -r val muted < <(get_audio @DEFAULT_AUDIO_SINK@)
        label="$(get_audio_label @DEFAULT_AUDIO_SINK@)"
        show_osd volume "$val" "$muted" "$label"
        ;;
    mic-mute)
        wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle
        read -r val muted < <(get_audio @DEFAULT_AUDIO_SOURCE@)
        label="$(get_audio_label @DEFAULT_AUDIO_SOURCE@)"
        show_osd mic "$val" "$muted" "$label"
        ;;
    bright-up)
        brightnessctl -e4 -n2 set 5%+ >/dev/null
        val="$(brightnessctl -m | awk -F, '{gsub(/%/,"",$4); print $4}')"
        show_osd brightness "$val" false ""
        ;;
    bright-down)
        brightnessctl -e4 -n2 set 5%- >/dev/null
        val="$(brightnessctl -m | awk -F, '{gsub(/%/,"",$4); print $4}')"
        show_osd brightness "$val" false ""
        ;;
    *)
        echo "Usage: $0 {vol-up|vol-down|vol-mute|mic-mute|bright-up|bright-down}" >&2
        exit 2
        ;;
esac
