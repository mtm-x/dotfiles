#!/usr/bin/env bash
# Lightweight BlueZ D-Bus listener for Bluetooth connect/disconnect notifications
# Debounces dual-mode BLE/Classic earbuds so secondary LE drops never fire false disconnects.
set -u

LOCK_FILE="${XDG_RUNTIME_DIR:-/tmp}/bt-notify.lock"
STATE_DIR="${XDG_RUNTIME_DIR:-/tmp}/bt-notify-state"
mkdir -p "$STATE_DIR"
exec 9>"$LOCK_FILE"
flock -n 9 || exit 0

get_prop() {
    local path="$1" iface="$2" prop="$3"
    busctl get-property org.bluez "$path" "$iface" "$prop" 2>/dev/null
}

# Returns 0 if any paired BlueZ device with the same Alias is currently connected
alias_still_connected() {
    local target_alias="$1"
    local dev paired conn raw_a alias_val
    while IFS= read -r dev; do
        [[ "$dev" == /org/bluez/hci*/dev_* ]] || continue
        paired="$(get_prop "$dev" org.bluez.Device1 Paired)"
        [[ "$paired" == "b true" ]] || continue
        conn="$(get_prop "$dev" org.bluez.Device1 Connected)"
        [[ "$conn" == "b true" ]] || continue
        raw_a="$(get_prop "$dev" org.bluez.Device1 Alias)"
        alias_val="${raw_a#s \"}"
        alias_val="${alias_val%\"}"
        if [[ "$alias_val" == "$target_alias" ]]; then
            return 0
        fi
    done < <(busctl tree --list org.bluez 2>/dev/null)
    return 1
}

notify_bt() {
    local path="$1" state="$2"
    local paired raw_name name body icon title raw_bat bat key state_file prev_state cur_conn

    # Ignore unpaired transient BLE devices
    paired="$(get_prop "$path" org.bluez.Device1 Paired)"
    [[ "$paired" == "b true" ]] || return 0

    raw_name="$(get_prop "$path" org.bluez.Device1 Alias)"
    name="${raw_name#s \"}"
    name="${name%\"}"
    [[ -z "$name" || "$name" == "$raw_name" ]] && name="${path##*/}"

    if [[ "$state" == "false" ]]; then
        # Debounce 1.5s to filter transient reconnects & dual-mode BLE sub-link drops
        sleep 1.5
        cur_conn="$(get_prop "$path" org.bluez.Device1 Connected)"
        [[ "$cur_conn" == "b true" ]] && return 0
        if alias_still_connected "$name"; then
            return 0
        fi
    fi

    key="$(printf '%s' "$name" | tr -c 'A-Za-z0-9._-' '_')"
    state_file="$STATE_DIR/$key"
    prev_state="$(cat "$state_file" 2>/dev/null || true)"
    [[ "$prev_state" == "$state" ]] && return 0
    printf '%s' "$state" > "$state_file"

    if [[ "$state" == "true" ]]; then
        sleep 0.6
        raw_bat="$(get_prop "$path" org.bluez.Battery1 Percentage)"
        bat="${raw_bat#y }"
        if [[ -n "$bat" && "$bat" =~ ^[0-9]+$ ]]; then
            body="${name}  (${bat}%)"
        else
            body="$name"
        fi
        title="Bluetooth Connected"
        icon="bluetooth"
    else
        title="Bluetooth Disconnected"
        body="$name"
        icon="bluetooth"
    fi

    notify-send \
        -a "Bluetooth" \
        -i "$icon" \
        -h "string:x-canonical-private-synchronous:bt-${key}" \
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
