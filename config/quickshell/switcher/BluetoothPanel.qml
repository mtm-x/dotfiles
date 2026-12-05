import Quickshell
import Quickshell.Wayland
import Quickshell.Bluetooth
import QtQuick
import QtQuick.Layouts

Item {
    id: bt

    property string themeId: "sumi-ink"
    property color accentColor: "#dc2626"
    property color accentAlt: "#991b1b"
    property color accentAura: "#38dc2626"
    property color fgOnAccent: "#070709"
    property color borderColor: "#1BFFFFFF"
    property int panelRadius: 14
    property int topMargin: 44

    // Restrained modern active tint (never floods the card with alarm red in Sumi-Ink)
    readonly property color uiAccent: themeId === "kintsugi" ? "#d4b16a" : "#f5f5f7"
    readonly property color uiAccentFg: themeId === "kintsugi" ? "#0b0a08" : "#09090b"
    readonly property color liveGreen: "#34d399"
    readonly property string uiFont: "Inter"
    readonly property string iconFont: "CaskaydiaCove Nerd Font"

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
        if (dev.pairing) return "Pairing…";
        if (dev.state === BluetoothDeviceState.Connecting) return "Connecting…";
        if (dev.state === BluetoothDeviceState.Disconnecting) return "Disconnecting…";
        if (dev.connected) {
            if (dev.batteryAvailable && dev.battery >= 0) {
                var pct = dev.battery <= 1.0 ? Math.round(dev.battery * 100) : Math.round(dev.battery);
                return "Connected · " + pct + "%";
            }
            return "Connected";
        }
        if (dev.paired) return "Saved";
        return "Tap to pair";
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

    // Modern Minimal Bluetooth Popover (LazyLoaded = 0 KB idle RAM)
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

                MouseArea {
                    anchors.fill: parent
                    onClicked: bt.close()
                }

                Rectangle {
                    id: panel
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: bt.topMargin
                    anchors.rightMargin: 12
                    width: 348
                    height: Math.min(480, contentCol.implicitHeight + 32)
                    radius: 18
                    color: "#EC0B0B0E"
                    border.width: 1
                    border.color: "#1AFFFFFF"
                    opacity: 0
                    transform: Translate { id: panelSlide; y: -8 }

                    Component.onCompleted: opacity = 1

                    Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                    NumberAnimation {
                        target: panelSlide
                        property: "y"
                        from: -8
                        to: 0
                        duration: 170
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

                        // Header
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Text {
                                text: btWin.powered ? "󰂯" : "󰂲"
                                color: btWin.powered ? bt.uiAccent : "#62626a"
                                font.family: bt.iconFont
                                font.pixelSize: 16
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "Bluetooth"
                                color: "#f5f5f7"
                                font.family: bt.uiFont
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                            }

                            // Scan chip
                            Rectangle {
                                visible: btWin.powered
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 30
                                radius: 15
                                color: btWin.scanning ? "#22FFFFFF" : (scanMa.containsMouse ? "#14FFFFFF" : "transparent")

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰑓"
                                    color: btWin.scanning ? "#f5f5f7" : (scanMa.containsMouse ? "#e4e4e7" : "#71717a")
                                    font.family: bt.iconFont
                                    font.pixelSize: 14

                                    RotationAnimator on rotation {
                                        from: 0
                                        to: 360
                                        duration: 1000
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

                            // Clean pill power switch
                            Rectangle {
                                Layout.preferredWidth: 40
                                Layout.preferredHeight: 22
                                radius: 11
                                color: btWin.powered ? bt.uiAccent : "#24FFFFFF"

                                Behavior on color { ColorAnimation { duration: 150 } }

                                Rectangle {
                                    width: 16
                                    height: 16
                                    radius: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: btWin.powered ? 21 : 3
                                    color: btWin.powered ? bt.uiAccentFg : "#d4d4d8"

                                    Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: bt.togglePower()
                                }
                            }
                        }

                        // Subtle divider
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: "#12FFFFFF"
                        }

                        // Empty / Off state
                        ColumnLayout {
                            visible: !btWin.powered || btWin.sortedDevices.length === 0
                            Layout.fillWidth: true
                            Layout.topMargin: 22
                            Layout.bottomMargin: 22
                            spacing: 8

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: !bt.adapter ? "󰂲" : (!btWin.powered ? "󰂲" : "󰂯")
                                color: "#2EFFFFFF"
                                font.family: bt.iconFont
                                font.pixelSize: 28
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: !bt.adapter ? "No adapter" : (!btWin.powered ? "Bluetooth is off" : (btWin.scanning ? "Searching nearby…" : "No devices"))
                                color: "#71717a"
                                font.family: bt.uiFont
                                font.pixelSize: 12
                            }
                        }

                        // Device list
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
                                height: 56
                                radius: 13

                                readonly property var dev: modelData
                                readonly property bool isConn: dev ? dev.connected : false
                                readonly property bool isBusy: dev ? (dev.pairing || dev.state === BluetoothDeviceState.Connecting || dev.state === BluetoothDeviceState.Disconnecting) : false
                                readonly property bool isSel: index === bt.selectedIdx || rowMa.containsMouse

                                color: isConn ? "#18FFFFFF" : (isSel ? "#12FFFFFF" : "#08FFFFFF")
                                border.width: 1
                                border.color: isConn ? "#2CFFFFFF" : (isSel ? "#1CFFFFFF" : "transparent")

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
                                    anchors.rightMargin: 11
                                    spacing: 11

                                    // Circular icon badge
                                    Rectangle {
                                        Layout.preferredWidth: 36
                                        Layout.preferredHeight: 36
                                        radius: 18
                                        color: devRow.isConn ? bt.uiAccent : "#14FFFFFF"

                                        Behavior on color { ColorAnimation { duration: 130 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: bt.deviceIcon(devRow.dev)
                                            color: devRow.isConn ? bt.uiAccentFg : "#d4d4d8"
                                            font.family: bt.iconFont
                                            font.pixelSize: 16
                                        }
                                    }

                                    // Name & status
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            text: bt.deviceLabel(devRow.dev)
                                            color: devRow.isConn || devRow.isSel ? "#f5f5f7" : "#d4d4d8"
                                            font.family: bt.uiFont
                                            font.pixelSize: 13
                                            font.weight: devRow.isConn ? Font.DemiBold : Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: bt.statusText(devRow.dev)
                                            color: devRow.isConn ? bt.liveGreen : "#71717a"
                                            font.family: bt.uiFont
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                    }

                                    // Forget button on hover for paired devices
                                    Rectangle {
                                        visible: devRow.dev && devRow.dev.paired && (rowMa.containsMouse || forgetMa.containsMouse)
                                        Layout.preferredWidth: 28
                                        Layout.preferredHeight: 28
                                        radius: 14
                                        color: forgetMa.containsMouse ? "#28ef4444" : "transparent"

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰆴"
                                            color: forgetMa.containsMouse ? "#f87171" : "#71717a"
                                            font.family: bt.iconFont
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

                                    // Live connected dot
                                    Rectangle {
                                        visible: devRow.isConn || devRow.isBusy
                                        Layout.preferredWidth: 7
                                        Layout.preferredHeight: 7
                                        radius: 4
                                        color: devRow.isConn ? bt.liveGreen : "#a1a1aa"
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
