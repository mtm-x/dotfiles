import Quickshell
import Quickshell.Wayland
import Quickshell.Networking
import QtQuick
import QtQuick.Layouts

Item {
    id: wf

    property color accentColor: "#dc2626"
    property color accentAlt: "#991b1b"
    property color accentAura: "#38dc2626"
    property color fgOnAccent: "#070709"
    property color borderColor: "#1BFFFFFF"
    property int panelRadius: 12
    property int topMargin: 44

    property bool open: false
    property int selectedIdx: 0
    property string pskTargetSsid: ""
    property bool showPsk: false

    readonly property var wifiDevice: {
        var devs = Networking.devices ? Networking.devices.values : [];
        for (var i = 0; i < devs.length; i++) {
            if (devs[i] && devs[i].type === DeviceType.Wifi)
                return devs[i];
        }
        return null;
    }

    function toggle() {
        if (wf.open) {
            wf.close();
            return;
        }
        wf.selectedIdx = 0;
        wf.pskTargetSsid = "";
        wf.showPsk = false;
        if (wf.wifiDevice && Networking.wifiEnabled) {
            try { wf.wifiDevice.scannerEnabled = true; } catch (e) {}
        }
        wf.open = true;
    }

    function close() {
        if (wf.wifiDevice && wf.wifiDevice.scannerEnabled) {
            try { wf.wifiDevice.scannerEnabled = false; } catch (e) {}
        }
        wf.pskTargetSsid = "";
        wf.showPsk = false;
        wf.open = false;
    }

    function togglePower() {
        if (Networking.wifiEnabled && wf.wifiDevice && wf.wifiDevice.scannerEnabled) {
            try { wf.wifiDevice.scannerEnabled = false; } catch (e) {}
        }
        Networking.wifiEnabled = !Networking.wifiEnabled;
    }

    function toggleScan() {
        if (!wf.wifiDevice || !Networking.wifiEnabled) return;
        wf.wifiDevice.scannerEnabled = !wf.wifiDevice.scannerEnabled;
    }

    function signalPct(net) {
        if (!net) return 0;
        var s = net.signalStrength;
        if (s <= 1.0) return Math.max(0, Math.min(100, Math.round(s * 100)));
        return Math.max(0, Math.min(100, Math.round(s)));
    }

    function signalIcon(net) {
        var p = signalPct(net);
        if (p < 20) return "󰤯";
        if (p < 40) return "󰤟";
        if (p < 65) return "󰤢";
        if (p < 85) return "󰤥";
        return "󰤨";
    }

    function isSecured(net) {
        if (!net) return false;
        return net.security !== WifiSecurityType.Open && net.security !== WifiSecurityType.Owe;
    }

    function statusText(net) {
        if (!net) return "";
        if (net.state === ConnectionState.Connecting) return "Connecting...";
        if (net.state === ConnectionState.Disconnecting) return "Disconnecting...";
        var pct = signalPct(net) + "%";
        if (net.connected) return "Connected · " + pct;
        if (net.known) return "Saved · " + pct;
        return pct;
    }

    function activateNetwork(net) {
        if (!net) return;
        if (net.connected || net.state === ConnectionState.Connecting) {
            wf.pskTargetSsid = "";
            try { net.disconnect(); } catch (e) {}
            return;
        }
        if (net.known || !wf.isSecured(net)) {
            wf.pskTargetSsid = "";
            try { net.connect(); } catch (e) {}
            return;
        }
        // Toggle inline password field for secured unknown network
        if (wf.pskTargetSsid === net.name) {
            wf.pskTargetSsid = "";
        } else {
            wf.showPsk = false;
            wf.pskTargetSsid = net.name;
        }
    }

    function submitPassword(net, psk) {
        if (!net || !psk || psk.length === 0) return;
        wf.pskTargetSsid = "";
        wf.showPsk = false;
        try { net.connectWithPsk(psk); } catch (e) {}
    }

    function forgetNetwork(net) {
        if (!net) return;
        if (wf.pskTargetSsid === net.name) wf.pskTargetSsid = "";
        try { net.forget(); } catch (e) {}
    }

    // =====================================================================
    // TOP-RIGHT WI-FI POPOVER (LAZYLOADED = 0 KB IDLE RAM)
    // =====================================================================
    LazyLoader {
        active: wf.open

        PanelWindow {
            id: wfWin

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-wifi"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            readonly property bool powered: Networking.wifiEnabled
            readonly property bool scanning: wf.wifiDevice ? wf.wifiDevice.scannerEnabled : false
            readonly property var rawNets: (wf.wifiDevice && wf.wifiDevice.networks) ? wf.wifiDevice.networks.values : []

            readonly property var sortedNetworks: {
                var byName = {};
                for (var i = 0; i < rawNets.length; i++) {
                    var n = rawNets[i];
                    if (!n || !n.name || n.name.trim() === "") continue;
                    var existing = byName[n.name];
                    if (!existing || n.connected || (!existing.connected && n.signalStrength > existing.signalStrength)) {
                        byName[n.name] = n;
                    }
                }
                var list = [];
                for (var k in byName) list.push(byName[k]);

                function rank(n) {
                    if (n.connected) return 0;
                    if (n.state === ConnectionState.Connecting) return 1;
                    if (n.known) return 2;
                    return 3;
                }
                list.sort(function(a, b) {
                    var ra = rank(a), rb = rank(b);
                    if (ra !== rb) return ra - rb;
                    return b.signalStrength - a.signalStrength;
                });
                return list;
            }

            Item {
                id: wfRoot
                anchors.fill: parent
                focus: wf.pskTargetSsid === ""

                Keys.onEscapePressed: {
                    if (wf.pskTargetSsid !== "")
                        wf.pskTargetSsid = "";
                    else
                        wf.close();
                }
                Keys.onDownPressed: {
                    if (wf.pskTargetSsid === "" && wfWin.sortedNetworks.length > 0)
                        wf.selectedIdx = (wf.selectedIdx + 1) % wfWin.sortedNetworks.length;
                }
                Keys.onUpPressed: {
                    if (wf.pskTargetSsid === "" && wfWin.sortedNetworks.length > 0)
                        wf.selectedIdx = (wf.selectedIdx + wfWin.sortedNetworks.length - 1) % wfWin.sortedNetworks.length;
                }
                Keys.onReturnPressed: {
                    if (wf.pskTargetSsid === "" && wfWin.powered && wf.selectedIdx >= 0 && wf.selectedIdx < wfWin.sortedNetworks.length)
                        wf.activateNetwork(wfWin.sortedNetworks[wf.selectedIdx]);
                }
                Keys.onEnterPressed: {
                    if (wf.pskTargetSsid === "" && wfWin.powered && wf.selectedIdx >= 0 && wf.selectedIdx < wfWin.sortedNetworks.length)
                        wf.activateNetwork(wfWin.sortedNetworks[wf.selectedIdx]);
                }
                Keys.onPressed: function(ev) {
                    if (wf.pskTargetSsid !== "") return;
                    if (ev.key === Qt.Key_J && wfWin.sortedNetworks.length > 0) {
                        wf.selectedIdx = (wf.selectedIdx + 1) % wfWin.sortedNetworks.length;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_K && wfWin.sortedNetworks.length > 0) {
                        wf.selectedIdx = (wf.selectedIdx + wfWin.sortedNetworks.length - 1) % wfWin.sortedNetworks.length;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_S) {
                        wf.toggleScan();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_P) {
                        wf.togglePower();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Space && wfWin.powered && wf.selectedIdx >= 0 && wf.selectedIdx < wfWin.sortedNetworks.length) {
                        wf.activateNetwork(wfWin.sortedNetworks[wf.selectedIdx]);
                        ev.accepted = true;
                    }
                }

                // Invisible click-outside dismiss
                MouseArea {
                    anchors.fill: parent
                    onClicked: wf.close()
                }

                // Sculpted top-right popover (matches AudioPanel & BluetoothPanel)
                Rectangle {
                    id: panel
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: wf.topMargin
                    anchors.rightMargin: 12
                    width: 344
                    height: Math.min(480, contentCol.implicitHeight + 32)
                    radius: wf.panelRadius
                    color: "#EA09090C"
                    border.width: 1
                    border.color: wf.borderColor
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
                                text: wfWin.powered ? "󰤨" : "󰤭"
                                color: wfWin.powered ? wf.accentColor : "#68655f"
                                font.family: "CaskaydiaCove Nerd Font"
                                font.pixelSize: 16
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "Wi-Fi"
                                color: "#f4f1ea"
                                font.family: "CaskaydiaCove Nerd Font"
                                font.pixelSize: 13
                                font.bold: true
                            }

                            // Scan button
                            Rectangle {
                                visible: wfWin.powered && wf.wifiDevice !== null
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                radius: 14
                                color: wfWin.scanning ? wf.accentAura : (scanMa.containsMouse ? "#18FFFFFF" : "transparent")
                                border.width: wfWin.scanning ? 1 : 0
                                border.color: wf.accentColor

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰑓"
                                    color: wfWin.scanning ? wf.accentColor : (scanMa.containsMouse ? "#f4f1ea" : "#8c8780")
                                    font.family: "CaskaydiaCove Nerd Font"
                                    font.pixelSize: 14

                                    RotationAnimator on rotation {
                                        from: 0
                                        to: 360
                                        duration: 1100
                                        loops: Animation.Infinite
                                        running: wfWin.scanning
                                    }
                                }

                                MouseArea {
                                    id: scanMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: wf.toggleScan()
                                }
                            }

                            // Power switch
                            Rectangle {
                                Layout.preferredWidth: 38
                                Layout.preferredHeight: 22
                                radius: 11
                                color: wfWin.powered ? wf.accentColor : "#20FFFFFF"

                                Behavior on color { ColorAnimation { duration: 150 } }

                                Rectangle {
                                    width: 16
                                    height: 16
                                    radius: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: wfWin.powered ? 19 : 3
                                    color: wfWin.powered ? wf.fgOnAccent : "#c4bfb7"

                                    Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: wf.togglePower()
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
                            visible: !wfWin.powered || wfWin.sortedNetworks.length === 0
                            Layout.fillWidth: true
                            Layout.topMargin: 20
                            Layout.bottomMargin: 20
                            spacing: 10

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: !wf.wifiDevice ? "󰤭" : (!wfWin.powered ? "󰤭" : "󰤨")
                                color: "#34FFFFFF"
                                font.family: "CaskaydiaCove Nerd Font"
                                font.pixelSize: 28
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: !wf.wifiDevice ? "No Wi-Fi device" : (!wfWin.powered ? "Off" : (wfWin.scanning ? "Scanning..." : "No networks"))
                                color: "#6e6a64"
                                font.family: "CaskaydiaCove Nerd Font"
                                font.pixelSize: 12
                            }
                        }

                        // ── NETWORK LIST ──
                        ListView {
                            id: netList
                            visible: wfWin.powered && wfWin.sortedNetworks.length > 0
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.min(370, contentHeight)
                            model: wfWin.sortedNetworks
                            spacing: 6
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            delegate: Rectangle {
                                id: netRow
                                width: netList.width
                                readonly property var net: modelData
                                readonly property bool isConn: net ? net.connected : false
                                readonly property bool isBusy: net ? (net.state === ConnectionState.Connecting || net.state === ConnectionState.Disconnecting) : false
                                readonly property bool isPrompt: net ? (wf.pskTargetSsid === net.name) : false
                                readonly property bool isSel: index === wf.selectedIdx || rowMa.containsMouse

                                height: isPrompt ? 102 : 54
                                radius: 11
                                color: isConn ? wf.accentAura : ((isSel || isPrompt) ? "#14FFFFFF" : "#0AFFFFFF")
                                border.width: 1
                                border.color: (isConn || isPrompt) ? wf.accentColor : (isSel ? "#22FFFFFF" : "#0EFFFFFF")
                                clip: true

                                Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }

                                ColumnLayout {
                                    anchors.fill: parent
                                    spacing: 0

                                    // Main clickable network row
                                    Item {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 54

                                        MouseArea {
                                            id: rowMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: wf.selectedIdx = index
                                            onClicked: wf.activateNetwork(netRow.net)
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 11
                                            anchors.rightMargin: 10
                                            spacing: 11

                                            // Signal icon well
                                            Rectangle {
                                                Layout.preferredWidth: 34
                                                Layout.preferredHeight: 34
                                                radius: 9
                                                color: netRow.isConn ? wf.accentColor : "#12FFFFFF"

                                                Behavior on color { ColorAnimation { duration: 130 } }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: wf.signalIcon(netRow.net)
                                                    color: netRow.isConn ? wf.fgOnAccent : "#d6d1c8"
                                                    font.family: "CaskaydiaCove Nerd Font"
                                                    font.pixelSize: 16
                                                }
                                            }

                                            // SSID + status
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: netRow.net ? netRow.net.name : ""
                                                    color: netRow.isConn || netRow.isSel ? "#f4f1ea" : "#c8c3ba"
                                                    font.family: "CaskaydiaCove Nerd Font"
                                                    font.pixelSize: 12
                                                    font.bold: netRow.isConn
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: wf.statusText(netRow.net)
                                                    color: netRow.isConn ? wf.accentColor : "#706c66"
                                                    font.family: "CaskaydiaCove Nerd Font"
                                                    font.pixelSize: 10
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            // Forget button (saved/connected networks, shown on hover)
                                            Rectangle {
                                                visible: netRow.net && (netRow.net.known || netRow.isConn) && (rowMa.containsMouse || forgetMa.containsMouse)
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
                                                    onClicked: wf.forgetNetwork(netRow.net)
                                                }
                                            }

                                            // Lock glyph for secured unsaved networks
                                            Text {
                                                visible: !netRow.isConn && !netRow.isBusy && netRow.net && wf.isSecured(netRow.net) && !(netRow.net.known && (rowMa.containsMouse || forgetMa.containsMouse))
                                                text: "󰌾"
                                                color: "#5c5852"
                                                font.family: "CaskaydiaCove Nerd Font"
                                                font.pixelSize: 11
                                            }

                                            // Connected / busy indicator dot
                                            Rectangle {
                                                visible: netRow.isConn || netRow.isBusy
                                                Layout.preferredWidth: 7
                                                Layout.preferredHeight: 7
                                                radius: 4
                                                color: netRow.isConn ? wf.accentColor : "#9c968d"
                                            }
                                        }
                                    }

                                    // Inline Password Drawer (only shown for active target SSID)
                                    RowLayout {
                                        visible: netRow.isPrompt
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 11
                                        Layout.rightMargin: 10
                                        Layout.bottomMargin: 10
                                        spacing: 6

                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 34
                                            radius: 8
                                            color: "#CC070709"
                                            border.width: 1
                                            border.color: pskInput.activeFocus ? wf.accentColor : "#22FFFFFF"

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 8
                                                spacing: 6

                                                TextInput {
                                                    id: pskInput
                                                    Layout.fillWidth: true
                                                    color: "#f4f1ea"
                                                    selectionColor: wf.accentColor
                                                    selectedTextColor: wf.fgOnAccent
                                                    font.family: "CaskaydiaCove Nerd Font"
                                                    font.pixelSize: 12
                                                    echoMode: wf.showPsk ? TextInput.Normal : TextInput.Password
                                                    clip: true
                                                    focus: netRow.isPrompt

                                                    onVisibleChanged: {
                                                        if (visible) {
                                                            text = "";
                                                            forceActiveFocus();
                                                        }
                                                    }

                                                    Keys.onReturnPressed: wf.submitPassword(netRow.net, text)
                                                    Keys.onEnterPressed: wf.submitPassword(netRow.net, text)
                                                    Keys.onEscapePressed: {
                                                        wf.pskTargetSsid = "";
                                                        wfRoot.forceActiveFocus();
                                                    }

                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        visible: pskInput.text === ""
                                                        text: "Password"
                                                        color: "#5c5852"
                                                        font.family: "CaskaydiaCove Nerd Font"
                                                        font.pixelSize: 12
                                                    }
                                                }

                                                Text {
                                                    text: wf.showPsk ? "󰈉" : "󰈈"
                                                    color: eyeMa.containsMouse ? "#f4f1ea" : "#706c66"
                                                    font.family: "CaskaydiaCove Nerd Font"
                                                    font.pixelSize: 13

                                                    MouseArea {
                                                        id: eyeMa
                                                        anchors.fill: parent
                                                        anchors.margins: -4
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: wf.showPsk = !wf.showPsk
                                                    }
                                                }
                                            }
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: 34
                                            Layout.preferredHeight: 34
                                            radius: 8
                                            color: pskInput.text.length > 0 ? wf.accentColor : "#14FFFFFF"

                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰁔"
                                                color: pskInput.text.length > 0 ? wf.fgOnAccent : "#625e58"
                                                font.family: "CaskaydiaCove Nerd Font"
                                                font.pixelSize: 15
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: wf.submitPassword(netRow.net, pskInput.text)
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
    }
}
