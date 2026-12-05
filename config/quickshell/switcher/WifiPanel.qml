import Quickshell
import Quickshell.Wayland
import Quickshell.Networking
import QtQuick
import QtQuick.Layouts

Item {
    id: wf

    property string themeId: "sumi-ink"
    property color accentColor: "#dc2626"
    property color accentAlt: "#991b1b"
    property color accentAura: "#38dc2626"
    property color fgOnAccent: "#070709"
    property color borderColor: "#1BFFFFFF"
    property int panelRadius: 14
    property int topMargin: 44

    readonly property color uiAccent: themeId === "kintsugi" ? "#d4b16a" : "#f5f5f7"
    readonly property color uiAccentFg: themeId === "kintsugi" ? "#0b0a08" : "#09090b"
    readonly property color liveGreen: "#34d399"
    readonly property string uiFont: "Inter"
    readonly property string iconFont: "CaskaydiaCove Nerd Font"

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
        if (net.state === ConnectionState.Connecting) return "Connecting…";
        if (net.state === ConnectionState.Disconnecting) return "Disconnecting…";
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

    // Modern Minimal Wi-Fi Popover (LazyLoaded = 0 KB idle RAM)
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

                MouseArea {
                    anchors.fill: parent
                    onClicked: wf.close()
                }

                Rectangle {
                    id: panel
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: wf.topMargin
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
                                text: wfWin.powered ? "󰤨" : "󰤭"
                                color: wfWin.powered ? wf.uiAccent : "#62626a"
                                font.family: wf.iconFont
                                font.pixelSize: 16
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "Wi-Fi"
                                color: "#f5f5f7"
                                font.family: wf.uiFont
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                            }

                            Rectangle {
                                visible: wfWin.powered && wf.wifiDevice !== null
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 30
                                radius: 15
                                color: wfWin.scanning ? "#22FFFFFF" : (scanMa.containsMouse ? "#14FFFFFF" : "transparent")

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰑓"
                                    color: wfWin.scanning ? "#f5f5f7" : (scanMa.containsMouse ? "#e4e4e7" : "#71717a")
                                    font.family: wf.iconFont
                                    font.pixelSize: 14

                                    RotationAnimator on rotation {
                                        from: 0
                                        to: 360
                                        duration: 1000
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

                            Rectangle {
                                Layout.preferredWidth: 40
                                Layout.preferredHeight: 22
                                radius: 11
                                color: wfWin.powered ? wf.uiAccent : "#24FFFFFF"

                                Behavior on color { ColorAnimation { duration: 150 } }

                                Rectangle {
                                    width: 16
                                    height: 16
                                    radius: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: wfWin.powered ? 21 : 3
                                    color: wfWin.powered ? wf.uiAccentFg : "#d4d4d8"

                                    Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: wf.togglePower()
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: "#12FFFFFF"
                        }

                        // Empty / Off state
                        ColumnLayout {
                            visible: !wfWin.powered || wfWin.sortedNetworks.length === 0
                            Layout.fillWidth: true
                            Layout.topMargin: 22
                            Layout.bottomMargin: 22
                            spacing: 8

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: !wf.wifiDevice ? "󰤭" : (!wfWin.powered ? "󰤭" : "󰤨")
                                color: "#2EFFFFFF"
                                font.family: wf.iconFont
                                font.pixelSize: 28
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: !wf.wifiDevice ? "No Wi-Fi device" : (!wfWin.powered ? "Wi-Fi is off" : (wfWin.scanning ? "Scanning…" : "No networks"))
                                color: "#71717a"
                                font.family: wf.uiFont
                                font.pixelSize: 12
                            }
                        }

                        // Network list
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

                                height: isPrompt ? 104 : 56
                                radius: 13
                                color: isConn ? "#18FFFFFF" : ((isSel || isPrompt) ? "#12FFFFFF" : "#08FFFFFF")
                                border.width: 1
                                border.color: (isConn || isPrompt) ? "#2CFFFFFF" : (isSel ? "#1CFFFFFF" : "transparent")
                                clip: true

                                Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }

                                ColumnLayout {
                                    anchors.fill: parent
                                    spacing: 0

                                    Item {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 56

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
                                            anchors.rightMargin: 11
                                            spacing: 11

                                            Rectangle {
                                                Layout.preferredWidth: 36
                                                Layout.preferredHeight: 36
                                                radius: 18
                                                color: netRow.isConn ? wf.uiAccent : "#14FFFFFF"

                                                Behavior on color { ColorAnimation { duration: 130 } }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: wf.signalIcon(netRow.net)
                                                    color: netRow.isConn ? wf.uiAccentFg : "#d4d4d8"
                                                    font.family: wf.iconFont
                                                    font.pixelSize: 16
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: netRow.net ? netRow.net.name : ""
                                                    color: netRow.isConn || netRow.isSel ? "#f5f5f7" : "#d4d4d8"
                                                    font.family: wf.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: netRow.isConn ? Font.DemiBold : Font.Medium
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: wf.statusText(netRow.net)
                                                    color: netRow.isConn ? wf.liveGreen : "#71717a"
                                                    font.family: wf.uiFont
                                                    font.pixelSize: 11
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            Rectangle {
                                                visible: netRow.net && (netRow.net.known || netRow.isConn) && (rowMa.containsMouse || forgetMa.containsMouse)
                                                Layout.preferredWidth: 28
                                                Layout.preferredHeight: 28
                                                radius: 14
                                                color: forgetMa.containsMouse ? "#28ef4444" : "transparent"

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "󰆴"
                                                    color: forgetMa.containsMouse ? "#f87171" : "#71717a"
                                                    font.family: wf.iconFont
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

                                            Text {
                                                visible: !netRow.isConn && !netRow.isBusy && netRow.net && wf.isSecured(netRow.net) && !(netRow.net.known && (rowMa.containsMouse || forgetMa.containsMouse))
                                                text: "󰌾"
                                                color: "#52525b"
                                                font.family: wf.iconFont
                                                font.pixelSize: 11
                                            }

                                            Rectangle {
                                                visible: netRow.isConn || netRow.isBusy
                                                Layout.preferredWidth: 7
                                                Layout.preferredHeight: 7
                                                radius: 4
                                                color: netRow.isConn ? wf.liveGreen : "#a1a1aa"
                                            }
                                        }
                                    }

                                    // Inline Password Input
                                    RowLayout {
                                        visible: netRow.isPrompt
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 11
                                        Layout.rightMargin: 11
                                        Layout.bottomMargin: 10
                                        spacing: 6

                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 34
                                            radius: 10
                                            color: "#CC070709"
                                            border.width: 1
                                            border.color: pskInput.activeFocus ? "#44FFFFFF" : "#1EFFFFFF"

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 11
                                                anchors.rightMargin: 9
                                                spacing: 6

                                                TextInput {
                                                    id: pskInput
                                                    Layout.fillWidth: true
                                                    color: "#f5f5f7"
                                                    selectionColor: wf.uiAccent
                                                    selectedTextColor: wf.uiAccentFg
                                                    font.family: wf.uiFont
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
                                                        color: "#52525b"
                                                        font.family: wf.uiFont
                                                        font.pixelSize: 12
                                                    }
                                                }

                                                Text {
                                                    text: wf.showPsk ? "󰈉" : "󰈈"
                                                    color: eyeMa.containsMouse ? "#f5f5f7" : "#71717a"
                                                    font.family: wf.iconFont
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
                                            radius: 10
                                            color: pskInput.text.length > 0 ? wf.uiAccent : "#14FFFFFF"

                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰁔"
                                                color: pskInput.text.length > 0 ? wf.uiAccentFg : "#52525b"
                                                font.family: wf.iconFont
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
