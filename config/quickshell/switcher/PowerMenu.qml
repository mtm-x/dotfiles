import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

Item {
    id: pm

    property string themeId: "sumi-ink"
    property color accentColor: "#dc2626"
    property color accentAlt: "#991b1b"
    property color accentAura: "#38dc2626"
    property color fgOnAccent: "#ffffff"
    property color bgColor: "#E807070A"
    property color cardBg: "#FF131318"
    property color borderColor: "#22FFFFFF"
    property int panelRadius: 14

    property bool open: false
    property int focusedIdx: 0

    // Power style selector state (LazyLoaded = 0 KB idle RAM)
    property bool pickerOpen: false
    property int pickerIndex: 1
    property string activeStyle: "capsule"

    readonly property var styleCatalog: [
        { id: "classic", num: "01", name: "Classic" },
        { id: "capsule", num: "02", name: "Capsule" },
        { id: "bento",   num: "03", name: "Bento" },
        { id: "rail",    num: "04", name: "Rail" },
        { id: "radial",  num: "05", name: "Radial" },
        { id: "split",   num: "06", name: "Split" },
        { id: "strip",   num: "07", name: "Strip" }
    ]

    function themeKanji() {
        if (pm.themeId === "monolith") return "零";
        if (pm.themeId === "kintsugi") return "紫";
        if (pm.themeId === "nordic") return "霜";
        if (pm.themeId === "matcha") return "茶";
        if (pm.themeId === "terracotta") return "陶";
        if (pm.themeId === "yozakura") return "桜";
        return "墨";
    }

    function formattedNow() {
        var d = new Date();
        var hh = (d.getHours() < 10 ? "0" : "") + d.getHours();
        var mm = (d.getMinutes() < 10 ? "0" : "") + d.getMinutes();
        return hh + ":" + mm;
    }

    readonly property var actions: [
        { id: "lock",      label: "Lock",      keyLabel: "L", icon: "󰌾", key: Qt.Key_L, danger: false, cmd: "pidof hyprlock || hyprlock" },
        { id: "suspend",   label: "Sleep",     keyLabel: "S", icon: "󰤄", key: Qt.Key_S, danger: false, cmd: "systemctl suspend" },
        { id: "logout",    label: "Logout",    keyLabel: "E", icon: "󰍃", key: Qt.Key_E, danger: false, cmd: "systemctl --user is-enabled --quiet session-shutdown-guard.service && timeout 4 python3 \"$HOME/.config/personal_scripts/session-manager.py\" save --kind shutdown >/dev/null 2>&1; hyprctl eval 'hl.dispatch(hl.dsp.exit())'" },
        { id: "hibernate", label: "Hibernate", keyLabel: "H", icon: "󰒲", key: Qt.Key_H, danger: false, cmd: "systemctl hibernate" },
        { id: "reboot",    label: "Reboot",    keyLabel: "R", icon: "󰜉", key: Qt.Key_R, danger: false, cmd: "systemctl --user is-enabled --quiet session-shutdown-guard.service && timeout 4 python3 \"$HOME/.config/personal_scripts/session-manager.py\" save --kind shutdown >/dev/null 2>&1; systemctl reboot" },
        { id: "shutdown",  label: "Power",     keyLabel: "P", icon: "󰐥", key: Qt.Key_P, danger: true,  cmd: "systemctl --user is-enabled --quiet session-shutdown-guard.service && timeout 4 python3 \"$HOME/.config/personal_scripts/session-manager.py\" save --kind shutdown >/dev/null 2>&1; systemctl poweroff" }
    ]

    Process {
        id: initStyleProc
        running: true
        command: ["sh", "-c", "cat \"$HOME/.config/hypr-themes/power_style\" 2>/dev/null || echo capsule"]
        stdout: SplitParser {
            onRead: function(line) {
                var s = line.trim();
                for (var i = 0; i < pm.styleCatalog.length; i++) {
                    if (pm.styleCatalog[i].id === s) {
                        pm.activeStyle = s;
                        break;
                    }
                }
            }
        }
    }

    Process {
        id: saveStyleProc
        running: false
    }

    function openPicker() {
        if (pm.pickerOpen) {
            pm.pickerOpen = false;
            return;
        }
        pm.open = false;
        var idx = 1;
        for (var i = 0; i < pm.styleCatalog.length; i++) {
            if (pm.styleCatalog[i].id === pm.activeStyle) {
                idx = i;
                break;
            }
        }
        pm.pickerIndex = idx;
        pm.pickerOpen = true;
    }

    function selectStyle(idx) {
        if (idx < 0 || idx >= pm.styleCatalog.length) return;
        var chosen = pm.styleCatalog[idx].id;
        pm.activeStyle = chosen;
        pm.pickerOpen = false;
        saveStyleProc.command = [
            "sh", "-c",
            "mkdir -p \"$HOME/.config/hypr-themes\" && printf '%s\\n' \"$1\" > \"$HOME/.config/hypr-themes/power_style\"",
            "sh", chosen
        ];
        saveStyleProc.running = true;
    }

    function toggle() {
        if (pm.open) {
            pm.open = false;
            return;
        }
        pm.pickerOpen = false;
        pm.focusedIdx = 0;
        pm.open = true;
    }

    function close() {
        pm.open = false;
        pm.pickerOpen = false;
    }

    function runAction(idx) {
        if (idx < 0 || idx >= pm.actions.length) return;
        var cmd = pm.actions[idx].cmd;
        pm.open = false;
        execProc.command = ["sh", "-c", cmd];
        execProc.running = true;
    }

    Process {
        id: execProc
        running: false
    }

    // =====================================================================
    // 1. POWER MENU OVERLAY (CAPSULE · BENTO · RAIL · RADIAL — 0 KB IDLE)
    // =====================================================================
    LazyLoader {
        active: pm.open

        PanelWindow {
            id: pmWin

            property bool _focusReleased: false
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-power"
            WlrLayershell.keyboardFocus: pmWin._focusReleased ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            Timer {
                interval: 60
                running: true
                onTriggered: pmWin._focusReleased = true
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Item {
                id: stage
                anchors.fill: parent
                focus: true
                opacity: 0

                Component.onCompleted: {
                    opacity = 1;
                    dockPill.scale = 1.0;
                    bentoBox.scale = 1.0;
                    railPanel.anchors.rightMargin = 18;
                    radialHub.scale = 1.0;
                }

                Behavior on opacity {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                Keys.onEscapePressed: pm.close()
                Keys.onLeftPressed: pm.focusedIdx = (pm.focusedIdx + pm.actions.length - 1) % pm.actions.length
                Keys.onRightPressed: pm.focusedIdx = (pm.focusedIdx + 1) % pm.actions.length
                Keys.onUpPressed: {
                    if (pm.activeStyle === "bento") pm.focusedIdx = (pm.focusedIdx + 3) % 6;
                    else pm.focusedIdx = (pm.focusedIdx + pm.actions.length - 1) % pm.actions.length;
                }
                Keys.onDownPressed: {
                    if (pm.activeStyle === "bento") pm.focusedIdx = (pm.focusedIdx + 3) % 6;
                    else pm.focusedIdx = (pm.focusedIdx + 1) % pm.actions.length;
                }
                Keys.onTabPressed: pm.focusedIdx = (pm.focusedIdx + 1) % pm.actions.length
                Keys.onBacktabPressed: pm.focusedIdx = (pm.focusedIdx + pm.actions.length - 1) % pm.actions.length
                Keys.onReturnPressed: pm.runAction(pm.focusedIdx)
                Keys.onEnterPressed: pm.runAction(pm.focusedIdx)
                Keys.onPressed: function(ev) {
                    if (ev.key === Qt.Key_Space) {
                        pm.runAction(pm.focusedIdx);
                        ev.accepted = true;
                        return;
                    }
                    if (ev.key === Qt.Key_J) {
                        pm.focusedIdx = (pm.activeStyle === "bento") ? ((pm.focusedIdx + 3) % 6) : ((pm.focusedIdx + 1) % 6);
                        ev.accepted = true;
                        return;
                    }
                    if (ev.key === Qt.Key_K) {
                        pm.focusedIdx = (pm.activeStyle === "bento") ? ((pm.focusedIdx + 3) % 6) : ((pm.focusedIdx + 5) % 6);
                        ev.accepted = true;
                        return;
                    }
                    if (ev.key === Qt.Key_1) { pm.focusedIdx = 0; ev.accepted = true; return; }
                    if (ev.key === Qt.Key_2) { pm.focusedIdx = 1; ev.accepted = true; return; }
                    if (ev.key === Qt.Key_3) { pm.focusedIdx = 2; ev.accepted = true; return; }
                    if (ev.key === Qt.Key_4) { pm.focusedIdx = 3; ev.accepted = true; return; }
                    if (ev.key === Qt.Key_5) { pm.focusedIdx = 4; ev.accepted = true; return; }
                    if (ev.key === Qt.Key_6) { pm.focusedIdx = 5; ev.accepted = true; return; }
                    for (var i = 0; i < pm.actions.length; i++) {
                        if (ev.key === pm.actions[i].key) {
                            pm.runAction(i);
                            ev.accepted = true;
                            return;
                        }
                    }
                }

                // Dimmed scrim
                Rectangle {
                    anchors.fill: parent
                    color: "#78040406"

                    MouseArea {
                        anchors.fill: parent
                        onClicked: pm.close()
                    }
                }

                // ── STYLE 02: CAPSULE (Kinetic Horizontal Accordion Pill) ──
                Rectangle {
                    id: dockPill
                    visible: pm.activeStyle === "capsule" || pm.activeStyle === "classic"
                    anchors.centerIn: parent
                    width: btnRow.implicitWidth + 24
                    height: 82
                    radius: 41
                    color: pm.bgColor
                    border.width: 1
                    border.color: pm.borderColor
                    scale: 0.92

                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutExpo } }
                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutExpo } }

                    MouseArea { anchors.fill: parent }

                    Row {
                        id: btnRow
                        anchors.centerIn: parent
                        spacing: 8

                        Repeater {
                            model: pm.actions

                            delegate: Rectangle {
                                id: pill
                                readonly property bool active: index === pm.focusedIdx
                                readonly property color fillCol: modelData.danger ? "#dc2626" : pm.accentColor
                                readonly property color txtCol: modelData.danger ? "#f4f1ea" : pm.fgOnAccent

                                width: active ? 148 : 58
                                height: 58
                                radius: 29
                                color: active ? fillCol : "#12FFFFFF"
                                clip: true

                                Behavior on width { NumberAnimation { duration: 210; easing.type: Easing.OutExpo } }
                                Behavior on color { ColorAnimation { duration: 150 } }

                                Row {
                                    anchors.centerIn: parent
                                    spacing: pill.active ? 9 : 0

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.icon
                                        color: pill.active ? pill.txtCol : (modelData.danger ? "#ef4444" : "#d8d3ca")
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 21
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.label
                                        visible: pill.width > 92
                                        opacity: pill.active ? 1.0 : 0.0
                                        color: pill.txtCol
                                        font.family: "Inter"
                                        font.pixelSize: 13
                                        font.bold: true
                                        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: pm.focusedIdx = index
                                    onClicked: pm.runAction(index)
                                }
                            }
                        }
                    }
                }

                // ── STYLE 03: BENTO (Architectural 3×2 Frosted Glass Grid) ──
                Rectangle {
                    id: bentoBox
                    visible: pm.activeStyle === "bento"
                    anchors.centerIn: parent
                    width: 552
                    height: 332
                    radius: 22
                    color: pm.bgColor
                    border.width: 1
                    border.color: pm.borderColor
                    scale: 0.93

                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutExpo } }

                    MouseArea { anchors.fill: parent }

                    GridLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        columns: 3
                        rowSpacing: 12
                        columnSpacing: 12

                        Repeater {
                            model: pm.actions

                            delegate: Rectangle {
                                id: bTile
                                readonly property bool active: index === pm.focusedIdx
                                readonly property color fillCol: modelData.danger ? "#dc2626" : pm.accentColor
                                readonly property color txtCol: modelData.danger ? "#f4f1ea" : pm.fgOnAccent

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 16
                                color: active ? fillCol : "#0FFFFFFF"
                                border.width: 1
                                border.color: active ? fillCol : "#14FFFFFF"
                                scale: active ? 1.02 : 1.0

                                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                Behavior on color { ColorAnimation { duration: 140 } }

                                Text {
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.topMargin: 10
                                    anchors.rightMargin: 12
                                    text: modelData.keyLabel
                                    color: bTile.active ? bTile.txtCol : "#5a5a64"
                                    opacity: bTile.active ? 0.65 : 0.8
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 10
                                    font.bold: true
                                }

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 10

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.icon
                                        color: bTile.active ? bTile.txtCol : (modelData.danger ? "#ef4444" : "#e4e0d8")
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 28
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.label
                                        color: bTile.active ? bTile.txtCol : "#a8a49c"
                                        font.family: "Inter"
                                        font.pixelSize: 13
                                        font.bold: bTile.active
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: pm.focusedIdx = index
                                    onClicked: pm.runAction(index)
                                }
                            }
                        }
                    }
                }

                // ── STYLE 04: RAIL (Vertical Right-Edge Docked Power Strip) ──
                Rectangle {
                    id: railPanel
                    visible: pm.activeStyle === "rail"
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: parent.right
                    anchors.rightMargin: -280
                    width: 248
                    height: railCol.implicitHeight + 28
                    radius: 20
                    color: pm.bgColor
                    border.width: 1
                    border.color: pm.borderColor

                    Behavior on anchors.rightMargin {
                        NumberAnimation { duration: 220; easing.type: Easing.OutExpo }
                    }

                    MouseArea { anchors.fill: parent }

                    Column {
                        id: railCol
                        anchors.centerIn: parent
                        width: parent.width - 24
                        spacing: 6

                        Repeater {
                            model: pm.actions

                            delegate: Rectangle {
                                id: rRow
                                readonly property bool active: index === pm.focusedIdx
                                readonly property color fillCol: modelData.danger ? "#dc2626" : pm.accentColor
                                readonly property color txtCol: modelData.danger ? "#f4f1ea" : pm.fgOnAccent

                                width: parent.width
                                height: 50
                                radius: 13
                                color: active ? fillCol : "#0BFFFFFF"

                                Behavior on color { ColorAnimation { duration: 140 } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 16
                                    anchors.rightMargin: 16
                                    spacing: 14

                                    Text {
                                        text: modelData.icon
                                        color: rRow.active ? rRow.txtCol : (modelData.danger ? "#ef4444" : "#d8d3ca")
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 19
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.label
                                        color: rRow.active ? rRow.txtCol : "#e4e0d8"
                                        font.family: "Inter"
                                        font.pixelSize: 14
                                        font.bold: rRow.active
                                    }

                                    Text {
                                        text: modelData.keyLabel
                                        color: rRow.active ? rRow.txtCol : "#68666e"
                                        opacity: rRow.active ? 0.7 : 0.9
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 11
                                        font.bold: true
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: pm.focusedIdx = index
                                    onClicked: pm.runAction(index)
                                }
                            }
                        }
                    }
                }

                // ── STYLE 05: RADIAL (Precision Circular Orbital Ring) ──
                Item {
                    id: radialHub
                    visible: pm.activeStyle === "radial"
                    anchors.centerIn: parent
                    width: 368
                    height: 368
                    scale: 0.90

                    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutExpo } }

                    // Subtle orbital ring guide
                    Rectangle {
                        anchors.centerIn: parent
                        width: 256
                        height: 256
                        radius: 128
                        color: "transparent"
                        border.width: 1
                        border.color: pm.borderColor
                    }

                    // Center hub readout showing active action
                    Rectangle {
                        id: centerDial
                        readonly property var cur: pm.actions[pm.focusedIdx] || pm.actions[0]
                        readonly property color ringCol: cur.danger ? "#dc2626" : pm.accentColor
                        anchors.centerIn: parent
                        width: 132
                        height: 132
                        radius: 66
                        color: pm.bgColor
                        border.width: 1
                        border.color: ringCol

                        Behavior on border.color { ColorAnimation { duration: 150 } }

                        Column {
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: centerDial.cur.icon
                                color: centerDial.ringCol
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 28
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: centerDial.cur.label
                                color: "#f4f1ea"
                                font.family: "Inter"
                                font.pixelSize: 13
                                font.bold: true
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pm.runAction(pm.focusedIdx)
                        }
                    }

                    // 6 orbital circular nodes
                    Repeater {
                        model: pm.actions

                        delegate: Rectangle {
                            id: radNode
                            readonly property bool active: index === pm.focusedIdx
                            readonly property real angleRad: (-Math.PI / 2.0) + (index * Math.PI / 3.0)
                            readonly property color fillCol: modelData.danger ? "#dc2626" : pm.accentColor
                            readonly property color txtCol: modelData.danger ? "#f4f1ea" : pm.fgOnAccent

                            width: active ? 68 : 58
                            height: active ? 68 : 58
                            radius: width / 2
                            x: Math.round((radialHub.width / 2) + Math.cos(angleRad) * 128 - (width / 2))
                            y: Math.round((radialHub.height / 2) + Math.sin(angleRad) * 128 - (height / 2))
                            color: active ? fillCol : pm.bgColor
                            border.width: 1
                            border.color: active ? fillCol : pm.borderColor

                            Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutExpo } }
                            Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutExpo } }
                            Behavior on color { ColorAnimation { duration: 140 } }

                            Text {
                                anchors.centerIn: parent
                                text: modelData.icon
                                color: radNode.active ? radNode.txtCol : (modelData.danger ? "#ef4444" : "#d8d3ca")
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: radNode.active ? 23 : 20
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: pm.focusedIdx = index
                                onClicked: pm.runAction(index)
                            }
                        }
                    }
                }

                // ── STYLE 06: SPLIT (Editorial 2-Column Session Card) ──
                Rectangle {
                    visible: pm.activeStyle === "split"
                    anchors.centerIn: parent
                    width: 560
                    height: 332
                    radius: Math.max(pm.panelRadius, 14)
                    color: pm.bgColor
                    border.width: 1
                    border.color: pm.borderColor

                    MouseArea { anchors.fill: parent }

                    RowLayout {
                        anchors.fill: parent
                        spacing: 0

                        // Left Editorial Pane: Live Time + Theme Watermark + Selected Action
                        Item {
                            Layout.preferredWidth: 214
                            Layout.fillHeight: true

                            Text {
                                anchors.centerIn: parent
                                text: pm.themeKanji()
                                color: "#0DFFFFFF"
                                font.family: "Noto Sans CJK JP"
                                font.pixelSize: 132
                                font.bold: true
                            }

                            Column {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 24
                                anchors.rightMargin: 20
                                spacing: 8

                                Text {
                                    text: pm.formattedNow()
                                    color: "#f4f1ea"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 42
                                    font.bold: true
                                }

                                Rectangle {
                                    width: 34
                                    height: 2
                                    radius: 1
                                    color: pm.accentColor
                                }

                                Text {
                                    text: pm.actions[pm.focusedIdx].label.toUpperCase()
                                    color: pm.actions[pm.focusedIdx].danger ? "#f87171" : pm.accentColor
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    font.bold: true
                                    font.letterSpacing: 2
                                }
                            }
                        }

                        // Vertical hairline divider
                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            Layout.topMargin: 18
                            Layout.bottomMargin: 18
                            color: pm.borderColor
                        }

                        // Right Action List
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.margins: 16
                            spacing: 6

                            Repeater {
                                model: pm.actions

                                delegate: Rectangle {
                                    id: spRow
                                    readonly property bool active: index === pm.focusedIdx
                                    readonly property color fillCol: modelData.danger ? "#dc2626" : pm.accentColor
                                    readonly property color txtCol: modelData.danger ? "#f4f1ea" : pm.fgOnAccent

                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Math.max(pm.panelRadius - 4, 8)
                                    color: active ? fillCol : "#0FFFFFFF"
                                    border.width: 1
                                    border.color: active ? fillCol : "#12FFFFFF"
                                    Behavior on color { ColorAnimation { duration: 130 } }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 12
                                        spacing: 12

                                        Text {
                                            text: modelData.icon
                                            color: spRow.active ? spRow.txtCol : (modelData.danger ? "#ef4444" : "#d8d3ca")
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 17
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.label
                                            color: spRow.active ? spRow.txtCol : "#e4e0d8"
                                            font.family: "Inter"
                                            font.pixelSize: 13
                                            font.bold: spRow.active
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: 22
                                            Layout.preferredHeight: 22
                                            radius: 5
                                            color: spRow.active ? "#24000000" : "#14FFFFFF"

                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData.keyLabel
                                                color: spRow.active ? spRow.txtCol : "#8a857d"
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.pixelSize: 10
                                                font.bold: true
                                            }
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: pm.focusedIdx = index
                                        onClicked: pm.runAction(index)
                                    }
                                }
                            }
                        }
                    }
                }

                // ── STYLE 07: STRIP (Full-Width Cinematic Letterbox Command Ribbon) ──
                Rectangle {
                    visible: pm.activeStyle === "strip"
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: 128
                    color: pm.bgColor

                    Rectangle {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 1
                        color: pm.borderColor
                    }

                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 1
                        color: pm.borderColor
                    }

                    MouseArea { anchors.fill: parent }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 60
                        anchors.rightMargin: 60
                        spacing: 0

                        Repeater {
                            model: pm.actions

                            delegate: Rectangle {
                                id: stCol
                                readonly property bool active: index === pm.focusedIdx
                                readonly property color hiCol: modelData.danger ? "#dc2626" : pm.accentColor

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                color: active ? (modelData.danger ? "#26dc2626" : "#16FFFFFF") : "transparent"
                                Behavior on color { ColorAnimation { duration: 140 } }

                                Rectangle {
                                    visible: index > 0
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    anchors.topMargin: 24
                                    anchors.bottomMargin: 24
                                    width: 1
                                    color: "#16FFFFFF"
                                }

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 10

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.icon
                                        color: stCol.active ? stCol.hiCol : (modelData.danger ? "#ef4444" : "#b8b3aa")
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: stCol.active ? 28 : 24
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.label.toUpperCase()
                                        color: stCol.active ? "#f4f1ea" : "#7e7971"
                                        font.family: "Inter"
                                        font.pixelSize: 11
                                        font.bold: stCol.active
                                        font.letterSpacing: 2
                                    }
                                }

                                // Accent sweep bar at bottom
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: stCol.active ? Math.round(parent.width * 0.65) : 0
                                    height: 3
                                    radius: 1
                                    color: stCol.hiCol
                                    Behavior on width { NumberAnimation { duration: 170; easing.type: Easing.OutExpo } }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: pm.focusedIdx = index
                                    onClicked: pm.runAction(index)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =====================================================================
    // 2. VISUAL POWER STYLE PICKER (5 STYLES — SUPER + SHIFT + L)
    // =====================================================================
    LazyLoader {
        active: pm.pickerOpen

        PanelWindow {
            id: styleWin

            property bool _focusReleased: false
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-power"
            WlrLayershell.keyboardFocus: styleWin._focusReleased ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            Timer {
                interval: 60
                running: true
                onTriggered: styleWin._focusReleased = true
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Item {
                id: styleStage
                anchors.fill: parent
                focus: true
                opacity: 0

                Component.onCompleted: {
                    opacity = 1;
                    styleDeck.scale = 1.0;
                }

                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                Keys.onEscapePressed: pm.pickerOpen = false
                Keys.onLeftPressed: pm.pickerIndex = (pm.pickerIndex + pm.styleCatalog.length - 1) % pm.styleCatalog.length
                Keys.onRightPressed: pm.pickerIndex = (pm.pickerIndex + 1) % pm.styleCatalog.length
                Keys.onTabPressed: pm.pickerIndex = (pm.pickerIndex + 1) % pm.styleCatalog.length
                Keys.onReturnPressed: pm.selectStyle(pm.pickerIndex)
                Keys.onEnterPressed: pm.selectStyle(pm.pickerIndex)
                Keys.onPressed: function(ev) {
                    if (ev.key === Qt.Key_H) {
                        pm.pickerIndex = (pm.pickerIndex + pm.styleCatalog.length - 1) % pm.styleCatalog.length;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_L) {
                        pm.pickerIndex = (pm.pickerIndex + 1) % pm.styleCatalog.length;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Space) {
                        pm.selectStyle(pm.pickerIndex);
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_1) { pm.selectStyle(0); ev.accepted = true; }
                    else if (ev.key === Qt.Key_2) { pm.selectStyle(1); ev.accepted = true; }
                    else if (ev.key === Qt.Key_3) { pm.selectStyle(2); ev.accepted = true; }
                    else if (ev.key === Qt.Key_4) { pm.selectStyle(3); ev.accepted = true; }
                    else if (ev.key === Qt.Key_5) { pm.selectStyle(4); ev.accepted = true; }
                    else if (ev.key === Qt.Key_6) { pm.selectStyle(5); ev.accepted = true; }
                    else if (ev.key === Qt.Key_7) { pm.selectStyle(6); ev.accepted = true; }
                }

                Rectangle {
                    anchors.fill: parent
                    color: "#78040406"

                    MouseArea {
                        anchors.fill: parent
                        onClicked: pm.pickerOpen = false
                    }
                }

                Rectangle {
                    id: styleDeck
                    anchors.centerIn: parent
                    width: Math.min(styleWin.width - 72, 1420)
                    height: 230
                    radius: 16
                    color: "#E80A0A0D"
                    border.width: 1
                    border.color: "#1CFFFFFF"
                    scale: 0.94

                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutExpo } }

                    MouseArea { anchors.fill: parent }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 10

                        Repeater {
                            model: pm.styleCatalog

                            delegate: Rectangle {
                                id: sCard
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                readonly property bool selected: index === pm.pickerIndex
                                readonly property bool isCurrent: modelData.id === pm.activeStyle

                                radius: 12
                                color: selected ? "#FF151519" : "#CC0E0E12"
                                border.width: selected ? 2 : 1
                                border.color: selected ? pm.accentColor : "#18FFFFFF"
                                scale: selected ? 1.015 : 0.985

                                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                Behavior on border.color { ColorAnimation { duration: 140 } }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 11
                                    spacing: 10

                                    // Miniature live schematic preview
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 8
                                        color: "#060608"
                                        border.width: 1
                                        border.color: "#16FFFFFF"
                                        clip: true

                                        // 01 Classic: 6-tile horizontal wlogout strip
                                        Row {
                                            visible: modelData.id === "classic"
                                            anchors.centerIn: parent
                                            spacing: 4

                                            Repeater {
                                                model: 6
                                                delegate: Rectangle {
                                                    width: 24
                                                    height: 44
                                                    radius: 4
                                                    color: index === 0 ? "#24FFFFFF" : "#111116"
                                                    border.width: 1
                                                    border.color: index === 0 ? pm.accentColor : "#20FFFFFF"

                                                    Rectangle {
                                                        anchors.centerIn: parent
                                                        width: 8; height: 8; radius: 4
                                                        color: index === 5 ? "#dc2626" : (index === 0 ? pm.accentColor : "#6e6a64")
                                                    }
                                                }
                                            }
                                        }

                                        // 02 Capsule: kinetic accordion pill
                                        Rectangle {
                                            visible: modelData.id === "capsule"
                                            anchors.centerIn: parent
                                            width: 162
                                            height: 32
                                            radius: 16
                                            color: "#121216"
                                            border.width: 1
                                            border.color: "#24FFFFFF"

                                            Row {
                                                anchors.centerIn: parent
                                                spacing: 4

                                                Rectangle { width: 46; height: 22; radius: 11; color: pm.accentColor }
                                                Rectangle { width: 18; height: 18; radius: 9; anchors.verticalCenter: parent.verticalCenter; color: "#20FFFFFF" }
                                                Rectangle { width: 18; height: 18; radius: 9; anchors.verticalCenter: parent.verticalCenter; color: "#20FFFFFF" }
                                                Rectangle { width: 18; height: 18; radius: 9; anchors.verticalCenter: parent.verticalCenter; color: "#20FFFFFF" }
                                                Rectangle { width: 18; height: 18; radius: 9; anchors.verticalCenter: parent.verticalCenter; color: "#20FFFFFF" }
                                                Rectangle { width: 18; height: 18; radius: 9; anchors.verticalCenter: parent.verticalCenter; color: "#36dc2626" }
                                            }
                                        }

                                        // 03 Bento: 3×2 architectural glass grid
                                        Rectangle {
                                            visible: modelData.id === "bento"
                                            anchors.centerIn: parent
                                            width: 122
                                            height: 76
                                            radius: 10
                                            color: "#111116"
                                            border.width: 1
                                            border.color: "#22FFFFFF"

                                            Grid {
                                                anchors.centerIn: parent
                                                columns: 3
                                                spacing: 5

                                                Repeater {
                                                    model: 6
                                                    delegate: Rectangle {
                                                        width: 32; height: 28; radius: 6
                                                        color: index === 0 ? pm.accentColor : (index === 5 ? "#30dc2626" : "#18FFFFFF")
                                                    }
                                                }
                                            }
                                        }

                                        // 04 Rail: right-edge vertical drawer
                                        Rectangle {
                                            visible: modelData.id === "rail"
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.rightMargin: 12
                                            width: 56
                                            height: 116
                                            radius: 8
                                            color: "#121217"
                                            border.width: 1
                                            border.color: "#24FFFFFF"

                                            Column {
                                                anchors.centerIn: parent
                                                spacing: 4

                                                Repeater {
                                                    model: 6
                                                    delegate: Rectangle {
                                                        width: 44; height: 13; radius: 4
                                                        color: index === 0 ? pm.accentColor : (index === 5 ? "#36dc2626" : "#16FFFFFF")
                                                    }
                                                }
                                            }
                                        }

                                        // 05 Radial: circular orbital dial
                                        Item {
                                            visible: modelData.id === "radial"
                                            anchors.centerIn: parent
                                            width: 100
                                            height: 100

                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 68; height: 68; radius: 34
                                                color: "transparent"
                                                border.width: 1
                                                border.color: "#22FFFFFF"
                                            }

                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 32; height: 32; radius: 16
                                                color: "#141418"
                                                border.width: 1
                                                border.color: pm.accentColor
                                            }

                                            Repeater {
                                                model: 6
                                                delegate: Rectangle {
                                                    readonly property real a: (-Math.PI / 2.0) + (index * Math.PI / 3.0)
                                                    width: index === 0 ? 16 : 13
                                                    height: width
                                                    radius: width / 2
                                                    x: Math.round(50 + Math.cos(a) * 34 - width / 2)
                                                    y: Math.round(50 + Math.sin(a) * 34 - height / 2)
                                                    color: index === 0 ? pm.accentColor : (index === 5 ? "#dc2626" : "#28FFFFFF")
                                                }
                                            }
                                        }

                                        // 06 Split: 2-column session card
                                        Rectangle {
                                            visible: modelData.id === "split"
                                            anchors.centerIn: parent
                                            width: 126
                                            height: 78
                                            radius: 8
                                            color: "#111116"
                                            border.width: 1
                                            border.color: "#22FFFFFF"

                                            Row {
                                                anchors.fill: parent
                                                anchors.margins: 6
                                                spacing: 6

                                                Rectangle {
                                                    width: 42; height: parent.height; radius: 5
                                                    color: "#18FFFFFF"
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: "14:05"
                                                        color: "#f4f1ea"
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 10
                                                        font.bold: true
                                                    }
                                                }

                                                Column {
                                                    width: 66; height: parent.height
                                                    spacing: 3
                                                    Repeater {
                                                        model: 5
                                                        delegate: Rectangle {
                                                            width: 66; height: 10; radius: 3
                                                            color: index === 0 ? pm.accentColor : (index === 4 ? "#44dc2626" : "#1CFFFFFF")
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        // 07 Strip: full-width letterbox command ribbon
                                        Rectangle {
                                            visible: modelData.id === "strip"
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: 36
                                            color: "#121218"
                                            border.width: 1
                                            border.color: "#24FFFFFF"

                                            Row {
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Repeater {
                                                    model: 6
                                                    delegate: Column {
                                                        spacing: 4
                                                        Rectangle {
                                                            anchors.horizontalCenter: parent.horizontalCenter
                                                            width: 14; height: 14; radius: 3
                                                            color: index === 0 ? pm.accentColor : (index === 5 ? "#dc2626" : "#26FFFFFF")
                                                        }
                                                        Rectangle {
                                                            width: 18; height: 2; radius: 1
                                                            color: index === 0 ? pm.accentColor : "transparent"
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Bottom label row
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 7

                                        Text {
                                            text: modelData.num
                                            color: sCard.selected ? pm.accentColor : "#5a5752"
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 11
                                            font.bold: true
                                        }

                                        Text {
                                            text: modelData.name
                                            color: sCard.selected ? "#f4f1ea" : "#9e9a93"
                                            font.family: "Inter"
                                            font.pixelSize: 13
                                            font.bold: true
                                        }

                                        Rectangle {
                                            visible: sCard.isCurrent
                                            Layout.preferredWidth: 6
                                            Layout.preferredHeight: 6
                                            radius: 3
                                            color: pm.accentColor
                                        }

                                        Item { Layout.fillWidth: true }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: pm.pickerIndex = index
                                    onClicked: pm.selectStyle(index)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
