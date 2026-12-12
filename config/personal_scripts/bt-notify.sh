#!/usr/bin/env bash
# Lightweight BlueZ D-Bus listener for Bluetooth connect/disconnect notifications
# and reliable auto-connect (keeps adapters Connectable and reconnects trusted devices
# on startup, Bluetooth power-on, and suspend resume).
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

ensure_adapter_connectable() {
    local adapter="$1"
    local powered conn
    powered="$(get_prop "$adapter" org.bluez.Adapter1 Powered)"
    [[ "$powered" == "b true" ]] || return 0
    conn="$(get_prop "$adapter" org.bluez.Adapter1 Connectable)"
    if [[ "$conn" != "b true" ]]; then
        busctl set-property org.bluez "$adapter" org.bluez.Adapter1 Connectable b true 2>/dev/null || true
    fi
}

autoconnect_trusted_devices() {
    local dev adapter paired trusted blocked conn
    while IFS= read -r dev; do
        [[ "$dev" == /org/bluez/hci*/dev_* ]] || continue
        adapter="${dev%/dev_*}"
        [[ "$(get_prop "$adapter" org.bluez.Adapter1 Powered)" == "b true" ]] || continue
        paired="$(get_prop "$dev" org.bluez.Device1 Paired)"
        [[ "$paired" == "b true" ]] || continue
        trusted="$(get_prop "$dev" org.bluez.Device1 Trusted)"
        [[ "$trusted" == "b true" ]] || continue
        blocked="$(get_prop "$dev" org.bluez.Device1 Blocked)"
        [[ "$blocked" == "b false" ]] || continue
        conn="$(get_prop "$dev" org.bluez.Device1 Connected)"
        [[ "$conn" == "b true" ]] && continue
        busctl call org.bluez "$dev" org.bluez.Device1 Connect >/dev/null 2>&1 &
    done < <(busctl tree --list org.bluez 2>/dev/null)
}

sync_adapters_and_autoconnect() {
    local delay="${1:-0}"
    local node
    (( delay > 0 )) && sleep "$delay"
    while IFS= read -r node; do
        [[ "$node" =~ ^/org/bluez/hci[0-9]+$ ]] || continue
        ensure_adapter_connectable "$node"
    done < <(busctl tree --list org.bluez 2>/dev/null)
    autoconnect_trusted_devices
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

# Ensure powered adapters stay Connectable and auto-connect trusted devices on startup
sync_adapters_and_autoconnect 2 &

path=""
sig_type=""
prop_name=""

dbus-monitor --system \
    "type='signal',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged',arg0='org.bluez.Device1'" \
    "type='signal',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged',arg0='org.bluez.Adapter1'" \
    "type='signal',interface='org.freedesktop.login1.Manager',member='PrepareForSleep'" \
    2>/dev/null | while IFS= read -r line; do
    if [[ "$line" == signal\ * ]]; then
        prop_name=""
        if [[ "$line" == *"member=PrepareForSleep"* ]]; then
            sig_type="sleep"
            path=""
        elif [[ "$line" =~ path=(/org/bluez/hci[0-9]+/dev_[^;[:space:]]+) ]]; then
            sig_type="device"
            path="${BASH_REMATCH[1]}"
        elif [[ "$line" =~ path=(/org/bluez/hci[0-9]+)(;|$|[[:space:]]) ]]; then
            sig_type="adapter"
            path="${BASH_REMATCH[1]}"
        else
            sig_type=""
            path=""
        fi
    elif [[ "$sig_type" == "sleep" ]]; then
        if [[ "$line" == *"boolean false"* ]]; then
            sig_type=""
            sync_adapters_and_autoconnect 3 &
        elif [[ "$line" == *"boolean true"* ]]; then
            sig_type=""
        fi
    elif [[ "$sig_type" == "device" && -n "$path" ]]; then
        if [[ "$line" == *'string "Connected"'* ]]; then
            prop_name="Connected"
        elif [[ "$prop_name" == "Connected" ]]; then
            if [[ "$line" == *"boolean true"* ]]; then
                prop_name=""
                notify_bt "$path" "true" &
            elif [[ "$line" == *"boolean false"* ]]; then
                prop_name=""
                notify_bt "$path" "false" &
            fi
        fi
    elif [[ "$sig_type" == "adapter" && -n "$path" ]]; then
        if [[ "$line" == *'string "Powered"'* ]]; then
            prop_name="Powered"
        elif [[ "$line" == *'string "Connectable"'* ]]; then
            prop_name="Connectable"
        elif [[ "$prop_name" == "Powered" ]]; then
            if [[ "$line" == *"boolean true"* ]]; then
                prop_name=""
                (sleep 1.5; ensure_adapter_connectable "$path"; autoconnect_trusted_devices) &
            elif [[ "$line" == *"boolean false"* ]]; then
                prop_name=""
            fi
        elif [[ "$prop_name" == "Connectable" ]]; then
            if [[ "$line" == *"boolean false"* ]]; then
                prop_name=""
                (sleep 0.5; ensure_adapter_connectable "$path") &
            elif [[ "$line" == *"boolean true"* ]]; then
                prop_name=""
            fi
        fi
    fi
done
