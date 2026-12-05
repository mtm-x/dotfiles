import Quickshell
import Quickshell.Wayland
import Quickshell.Bluetooth
import QtQuick
import QtQuick.Layouts

Item {
    id: bt

    property color accentColor: "#dc2626"
    property color accentAlt: "#991b1b"
    property color accentAura: "#38dc2626"
    property color fgOnAccent: "#070709"
    property color borderColor: "#1BFFFFFF"
    property int panelRadius: 12
    property int topMargin: 44

    property bool open: false
    property int selectedIdx: 0

    readonly property var adapter: Bluetooth.defaultAdapter

    function toggle() {
        if (bt.open) {
            bt.close();
            return;
        }
        bt.selectedIdx = 0;
        bt.open = true;
    }

    function close() {
        if (bt.adapter && bt.adapter.discovering) {
            try { bt.adapter.discovering = false; } catch (e) {}
        }
        bt.open = false;
    }

    function togglePower() {
        if (!bt.adapter) return;
        if (bt.adapter.enabled && bt.adapter.discovering) {
            try { bt.adapter.discovering = false; } catch (e) {}
        }
        bt.adapter.enabled = !bt.adapter.enabled;
    }

    function toggleScan() {
        if (!bt.adapter || !bt.adapter.enabled) return;
        bt.adapter.discovering = !bt.adapter.discovering;
    }

    function deviceIcon(dev) {
        if (!dev) return "󰂯";
        var ic = String(dev.icon || "").toLowerCase();
        var nm = String(dev.name || dev.deviceName || "").toLowerCase();
        if (ic.indexOf("headset") !== -1 || ic.indexOf("headphone") !== -1 || nm.indexOf("buds") !== -1 || nm.indexOf("pods") !== -1 || nm.indexOf("headphone") !== -1 || nm.indexOf("wh-") !== -1)
            return "󰋋";
        if (ic.indexOf("audio") !== -1 || ic.indexOf("speaker") !== -1)
            return "󰓃";
        if (ic.indexOf("keyboard") !== -1)
            return "󰌌";
        if (ic.indexOf("mouse") !== -1 || ic.indexOf("trackpad") !== -1)
            return "󰍽";
        if (ic.indexOf("gaming") !== -1 || ic.indexOf("joystick") !== -1 || nm.indexOf("controller") !== -1 || nm.indexOf("xbox") !== -1 || nm.indexOf("dualsense") !== -1)
            return "󰊴";
        if (ic.indexOf("phone") !== -1)
            return "󰏲";
        if (ic.indexOf("computer") !== -1 || ic.indexOf("laptop") !== -1)
            return "󰌢";
        return "󰂯";
    }

    function deviceLabel(dev) {
        if (!dev) return "";
        var n = (dev.name && dev.name !== "") ? dev.name : dev.deviceName;
        return (n && n !== "") ? n : (dev.address || "Unknown");
    }

    function looksLikeMac(str) {
        if (!str) return true;
        return /^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$/.test(str.trim());
    }

    function statusText(dev) {
        if (!dev) return "";
        if (dev.pairing) return "Pairing...";
        if (dev.state === BluetoothDeviceState.Connecting) return "Connecting...";
        if (dev.state === BluetoothDeviceState.Disconnecting) return "Disconnecting...";
        if (dev.connected) {
            if (dev.batteryAvailable && dev.battery >= 0) {
                var pct = dev.battery <= 1.0 ? Math.round(dev.battery * 100) : Math.round(dev.battery);
                return "Connected · " + pct + "%";
            }
            return "Connected";
        }
        if (dev.paired) return "Paired";
        return dev.address || "";
    }

    function activateDevice(dev) {
        if (!dev) return;
        if (dev.pairing) {
            try { dev.cancelPair(); } catch (e) {}
            return;
        }
        if (dev.connected || dev.state === BluetoothDeviceState.Connecting) {
            try { dev.disconnect(); } catch (e) {}
        } else if (dev.paired) {
            try { dev.connect(); } catch (e) {}
        } else {
            try {
                dev.trusted = true;
                dev.pair();
            } catch (e) {
                try { dev.connect(); } catch (e2) {}
            }
        }
    }

    function forgetDevice(dev) {
        if (!dev) return;
        try { dev.forget(); } catch (e) {}
    }

    // =====================================================================
    // TOP-RIGHT BLUETOOTH POPOVER (LAZYLOADED = 0 KB IDLE RAM)
    // =====================================================================
    LazyLoader {
        active: bt.open

        PanelWindow {
            id: btWin

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-bluetooth"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            readonly property var rawDevices: (bt.adapter && bt.adapter.devices) ? bt.adapter.devices.values : []
            readonly property bool powered: bt.adapter ? bt.adapter.enabled : false
            readonly property bool scanning: bt.adapter ? bt.adapter.discovering : false

            readonly property var sortedDevices: {
                var list = [];
                for (var i = 0; i < rawDevices.length; i++) {
                    var d = rawDevices[i];
                    if (!d) continue;
                    var nm = bt.deviceLabel(d);
                    // Hide unnamed raw-MAC BLE noise unless already paired/connected
                    if (!d.paired && !d.connected && !d.pairing && bt.looksLikeMac(nm))
                        continue;
                    list.push(d);
                }
                function rank(d) {
                    if (d.connected) return 0;
                    if (d.state === BluetoothDeviceState.Connecting || d.pairing) return 1;
                    if (d.paired) return 2;
                    return 3;
                }
                list.sort(function(a, b) {
                    var ra = rank(a), rb = rank(b);
                    if (ra !== rb) return ra - rb;
                    return bt.deviceLabel(a).localeCompare(bt.deviceLabel(b));
                });
                return list;
            }

            Item {
                id: btRoot
                anchors.fill: parent
                focus: true

                Keys.onEscapePressed: bt.close()
                Keys.onDownPressed: {
                    if (btWin.sortedDevices.length > 0)
                        bt.selectedIdx = (bt.selectedIdx + 1) % btWin.sortedDevices.length;
                }
                Keys.onUpPressed: {
                    if (btWin.sortedDevices.length > 0)
                        bt.selectedIdx = (bt.selectedIdx + btWin.sortedDevices.length - 1) % btWin.sortedDevices.length;
                }
                Keys.onReturnPressed: {
                    if (btWin.powered && bt.selectedIdx >= 0 && bt.selectedIdx < btWin.sortedDevices.length)
                        bt.activateDevice(btWin.sortedDevices[bt.selectedIdx]);
                }
                Keys.onEnterPressed: {
                    if (btWin.powered && bt.selectedIdx >= 0 && bt.selectedIdx < btWin.sortedDevices.length)
                        bt.activateDevice(btWin.sortedDevices[bt.selectedIdx]);
                }
                Keys.onPressed: function(ev) {
                    if (ev.key === Qt.Key_J && btWin.sortedDevices.length > 0) {
                        bt.selectedIdx = (bt.selectedIdx + 1) % btWin.sortedDevices.length;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_K && btWin.sortedDevices.length > 0) {
                        bt.selectedIdx = (bt.selectedIdx + btWin.sortedDevices.length - 1) % btWin.sortedDevices.length;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_S) {
                        bt.toggleScan();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_P) {
                        bt.togglePower();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Space && btWin.powered && bt.selectedIdx >= 0 && bt.selectedIdx < btWin.sortedDevices.length) {
                        bt.activateDevice(btWin.sortedDevices[bt.selectedIdx]);
                        ev.accepted = true;
                    }
                }

                // Invisible click-outside dismiss
                MouseArea {
                    anchors.fill: parent
                    onClicked: bt.close()
                }

                // Sculpted top-right popover (matches AudioPanel geometry)
                Rectangle {
                    id: panel
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: bt.topMargin
                    anchors.rightMargin: 12
                    width: 344
                    height: Math.min(480, contentCol.implicitHeight + 32)
                    radius: bt.panelRadius
                    color: "#EA09090C"
                    border.width: 1
                    border.color: bt.borderColor
                    opacity: 0
                    transform: Translate { id: panelSlide; y: -10 }

                    Component.onCompleted: opacity = 1

                    Behavior on opacity {
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }
                    Behavior on height {
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }

                    NumberAnimation {
                        target: panelSlide
                        property: "y"
                        from: -10
                        to: 0
                        duration: 180
                        easing.type: Easing.OutExpo
                        running: true
                    }

                    MouseArea { anchors.fill: parent }

                    ColumnLayout {
                        id: contentCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 16
                        spacing: 12

                        // ── HEADER: ICON · TITLE · SCAN · POWER SWITCH ──
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Text {
                                text: btWin.powered ? "󰂯" : "󰂲"
                                color: btWin.powered ? bt.accentColor : "#68655f"
                                font.family: "CaskaydiaCove Nerd Font"
                                font.pixelSize: 16
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "Bluetooth"
                                color: "#f4f1ea"
                                font.family: "CaskaydiaCove Nerd Font"
                                font.pixelSize: 13
                                font.bold: true
                            }

                            // Scan button (spins gently while discovering)
                            Rectangle {
                                visible: btWin.powered
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                radius: 14
                                color: btWin.scanning ? bt.accentAura : (scanMa.containsMouse ? "#18FFFFFF" : "transparent")
                                border.width: btWin.scanning ? 1 : 0
                                border.color: bt.accentColor

                                Text {
                                    id: scanGlyph
                                    anchors.centerIn: parent
                                    text: "󰑓"
                                    color: btWin.scanning ? bt.accentColor : (scanMa.containsMouse ? "#f4f1ea" : "#8c8780")
                                    font.family: "CaskaydiaCove Nerd Font"
                                    font.pixelSize: 14

                                    RotationAnimator on rotation {
                                        from: 0
                                        to: 360
                                        duration: 1100
                                        loops: Animation.Infinite
                                        running: btWin.scanning
                                    }
                                }

                                MouseArea {
                                    id: scanMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: bt.toggleScan()
                                }
                            }

                            // Clean minimal power switch
                            Rectangle {
                                Layout.preferredWidth: 38
                                Layout.preferredHeight: 22
                                radius: 11
                                color: btWin.powered ? bt.accentColor : "#20FFFFFF"

                                Behavior on color { ColorAnimation { duration: 150 } }

                                Rectangle {
                                    width: 16
                                    height: 16
                                    radius: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: btWin.powered ? 19 : 3
                                    color: btWin.powered ? bt.fgOnAccent : "#c4bfb7"

                                    Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: bt.togglePower()
                                }
                            }
                        }

                        // Hairline divider
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: "#14FFFFFF"
                        }

                        // ── OFF / EMPTY STATE ──
                        ColumnLayout {
                            visible: !btWin.powered || btWin.sortedDevices.length === 0
                            Layout.fillWidth: true
                            Layout.topMargin: 20
                            Layout.bottomMargin: 20
                            spacing: 10

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: !bt.adapter ? "󰂲" : (!btWin.powered ? "󰂲" : "󰂯")
                                color: "#34FFFFFF"
                                font.family: "CaskaydiaCove Nerd Font"
                                font.pixelSize: 28
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: !bt.adapter ? "No adapter" : (!btWin.powered ? "Off" : (btWin.scanning ? "Scanning..." : "No devices"))
                                color: "#6e6a64"
                                font.family: "CaskaydiaCove Nerd Font"
                                font.pixelSize: 12
                            }
                        }

                        // ── DEVICE LIST ──
                        ListView {
                            id: devList
                            visible: btWin.powered && btWin.sortedDevices.length > 0
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.min(370, contentHeight)
                            model: btWin.sortedDevices
                            spacing: 6
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            delegate: Rectangle {
                                id: devRow
                                width: devList.width
                                height: 54
                                radius: 11

                                readonly property var dev: modelData
                                readonly property bool isConn: dev ? dev.connected : false
                                readonly property bool isBusy: dev ? (dev.pairing || dev.state === BluetoothDeviceState.Connecting || dev.state === BluetoothDeviceState.Disconnecting) : false
                                readonly property bool isSel: index === bt.selectedIdx || rowMa.containsMouse

                                color: isConn ? bt.accentAura : (isSel ? "#14FFFFFF" : "#0AFFFFFF")
                                border.width: 1
                                border.color: isConn ? bt.accentColor : (isSel ? "#22FFFFFF" : "#0EFFFFFF")

                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }

                                MouseArea {
                                    id: rowMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: bt.selectedIdx = index
                                    onClicked: bt.activateDevice(devRow.dev)
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 11
                                    anchors.rightMargin: 10
                                    spacing: 11

                                    // Device icon well
                                    Rectangle {
                                        Layout.preferredWidth: 34
                                        Layout.preferredHeight: 34
                                        radius: 9
                                        color: devRow.isConn ? bt.accentColor : "#12FFFFFF"

                                        Behavior on color { ColorAnimation { duration: 130 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: bt.deviceIcon(devRow.dev)
                                            color: devRow.isConn ? bt.fgOnAccent : "#d6d1c8"
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 16
                                        }
                                    }

                                    // Device name + quiet status
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            text: bt.deviceLabel(devRow.dev)
                                            color: devRow.isConn || devRow.isSel ? "#f4f1ea" : "#c8c3ba"
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 12
                                            font.bold: devRow.isConn
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: bt.statusText(devRow.dev)
                                            color: devRow.isConn ? bt.accentColor : "#706c66"
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 10
                                            elide: Text.ElideRight
                                        }
                                    }

                                    // Forget button (paired devices only, revealed subtly on hover)
                                    Rectangle {
                                        visible: devRow.dev && devRow.dev.paired && (rowMa.containsMouse || forgetMa.containsMouse)
                                        Layout.preferredWidth: 26
                                        Layout.preferredHeight: 26
                                        radius: 7
                                        color: forgetMa.containsMouse ? "#32dc2626" : "transparent"

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰆴"
                                            color: forgetMa.containsMouse ? "#ef4444" : "#7c7770"
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 13
                                        }

                                        MouseArea {
                                            id: forgetMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: bt.forgetDevice(devRow.dev)
                                        }
                                    }

                                    // Quiet status dot / busy indicator
                                    Rectangle {
                                        visible: devRow.isConn || devRow.isBusy
                                        Layout.preferredWidth: 7
                                        Layout.preferredHeight: 7
                                        radius: 4
                                        color: devRow.isConn ? bt.accentColor : "#9c968d"
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
