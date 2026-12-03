#!/usr/bin/env bash
# Lightweight BlueZ D-Bus listener for Bluetooth connect/disconnect notifications
set -u

# Ensure only one instance runs per user session
LOCK_FILE="${XDG_RUNTIME_DIR:-/tmp}/bt-notify.lock"
exec 9>"$LOCK_FILE"
flock -n 9 || exit 0

get_prop() {
    local path="$1" iface="$2" prop="$3"
    busctl get-property org.bluez "$path" "$iface" "$prop" 2>/dev/null
}

notify_bt() {
    local path="$1" state="$2"
    local raw_name name body icon title raw_bat bat

    raw_name="$(get_prop "$path" org.bluez.Device1 Alias)"
    name="${raw_name#s \"}"
    name="${name%\"}"
    [[ -z "$name" || "$name" == "$raw_name" ]] && name="${path##*/}"

    if [[ "$state" == "true" ]]; then
        # Brief wait so BlueZ Battery1 interface can populate if supported
        sleep 0.6
        raw_bat="$(get_prop "$path" org.bluez.Battery1 Percentage)"
        bat="${raw_bat#y }"
        if [[ -n "$bat" && "$bat" =~ ^[0-9]+$ ]]; then
            body="${name}  (${bat}%)"
        else
            body="$name"
        fi
        title="Bluetooth Connected"
        icon="bluetooth-active"
    else
        title="Bluetooth Disconnected"
        body="$name"
        icon="bluetooth-disabled"
    fi

    notify-send \
        -a "Bluetooth" \
        -i "$icon" \
        -h "string:x-canonical-private-synchronous:bt-${path}" \
        "$title" "$body"
}

path=""
in_connected=0

dbus-monitor --system \
    "type='signal',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged',arg0='org.bluez.Device1'" \
    2>/dev/null | while IFS= read -r line; do
    if [[ "$line" == signal\ * ]]; then
        in_connected=0
        if [[ "$line" =~ path=(/org/bluez/[^;[:space:]]+) ]]; then
            path="${BASH_REMATCH[1]}"
        else
            path=""
        fi
    elif [[ -n "$path" && "$line" == *'string "Connected"'* ]]; then
        in_connected=1
    elif (( in_connected )); then
        if [[ "$line" == *"boolean true"* ]]; then
            in_connected=0
            notify_bt "$path" "true" &
        elif [[ "$line" == *"boolean false"* ]]; then
            in_connected=0
            notify_bt "$path" "false" &
        fi
    fi
done
