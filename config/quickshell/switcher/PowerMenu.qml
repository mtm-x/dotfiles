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
    property color fgOnAccent: "#070709"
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
        { id: "capsule", num: "02", name: "Capsule" }
    ]

    readonly property var actions: [
        { id: "lock",      label: "Lock",      icon: "󰌾", key: Qt.Key_L, danger: false, cmd: "pidof hyprlock || hyprlock" },
        { id: "suspend",   label: "Sleep",     icon: "󰤄", key: Qt.Key_S, danger: false, cmd: "systemctl suspend" },
        { id: "logout",    label: "Logout",    icon: "󰍃", key: Qt.Key_E, danger: false, cmd: "hyprctl eval 'hl.dispatch(hl.dsp.exit())'" },
        { id: "hibernate", label: "Hibernate", icon: "󰒲", key: Qt.Key_H, danger: false, cmd: "systemctl hibernate" },
        { id: "reboot",    label: "Reboot",    icon: "󰜉", key: Qt.Key_R, danger: false, cmd: "systemctl reboot" },
        { id: "shutdown",  label: "Power",     icon: "󰐥", key: Qt.Key_P, danger: true,  cmd: "systemctl poweroff" }
    ]

    Process {
        id: initStyleProc
        running: true
        command: ["sh", "-c", "cat \"$HOME/.config/hypr-themes/power_style\" 2>/dev/null || echo capsule"]
        stdout: SplitParser {
            onRead: function(line) {
                var s = line.trim();
                if (s === "classic" || s === "capsule")
                    pm.activeStyle = s;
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
        pm.pickerIndex = (pm.activeStyle === "classic") ? 0 : 1;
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
    // 1. MINIMAL KINETIC ACCORDION POWER CAPSULE (LAZYLOADED = 0 KB IDLE RAM)
    // =====================================================================
    LazyLoader {
        active: pm.open

        PanelWindow {
            id: pmWin

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-power"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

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
                }

                Behavior on opacity {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                Keys.onEscapePressed: pm.close()
                Keys.onLeftPressed: pm.focusedIdx = (pm.focusedIdx + pm.actions.length - 1) % pm.actions.length
                Keys.onRightPressed: pm.focusedIdx = (pm.focusedIdx + 1) % pm.actions.length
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
                    for (var i = 0; i < pm.actions.length; i++) {
                        if (ev.key === pm.actions[i].key) {
                            pm.runAction(i);
                            ev.accepted = true;
                            return;
                        }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: "#78040406"

                    MouseArea {
                        anchors.fill: parent
                        onClicked: pm.close()
                    }
                }

                Rectangle {
                    id: dockPill
                    anchors.centerIn: parent
                    width: btnRow.implicitWidth + 24
                    height: 82
                    radius: 41
                    color: pm.bgColor
                    border.width: 1
                    border.color: pm.borderColor
                    scale: 0.92

                    Behavior on scale {
                        NumberAnimation { duration: 180; easing.type: Easing.OutExpo }
                    }
                    Behavior on width {
                        NumberAnimation { duration: 200; easing.type: Easing.OutExpo }
                    }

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

                                Behavior on width {
                                    NumberAnimation { duration: 210; easing.type: Easing.OutExpo }
                                }
                                Behavior on color {
                                    ColorAnimation { duration: 150 }
                                }

                                Row {
                                    anchors.centerIn: parent
                                    spacing: pill.active ? 9 : 0

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.icon
                                        color: pill.active ? pill.txtCol : (modelData.danger ? "#ef4444" : "#d8d3ca")
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 21
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.label
                                        visible: pill.width > 92
                                        opacity: pill.active ? 1.0 : 0.0
                                        color: pill.txtCol
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 13
                                        font.bold: true

                                        Behavior on opacity {
                                            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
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
        }
    }

    // =====================================================================
    // 2. VISUAL POWER STYLE PICKER (CLASSIC vs CAPSULE — LAZYLOADED = 0 KB)
    // =====================================================================
    LazyLoader {
        active: pm.pickerOpen

        PanelWindow {
            id: styleWin

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-power"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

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

                Behavior on opacity {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                Keys.onEscapePressed: pm.pickerOpen = false
                Keys.onLeftPressed: pm.pickerIndex = (pm.pickerIndex + 1) % 2
                Keys.onRightPressed: pm.pickerIndex = (pm.pickerIndex + 1) % 2
                Keys.onTabPressed: pm.pickerIndex = (pm.pickerIndex + 1) % 2
                Keys.onReturnPressed: pm.selectStyle(pm.pickerIndex)
                Keys.onEnterPressed: pm.selectStyle(pm.pickerIndex)
                Keys.onPressed: function(ev) {
                    if (ev.key === Qt.Key_H || ev.key === Qt.Key_L) {
                        pm.pickerIndex = (pm.pickerIndex + 1) % 2;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Space) {
                        pm.selectStyle(pm.pickerIndex);
                        ev.accepted = true;
                    }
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
                    width: 616
                    height: 248
                    radius: pm.panelRadius + 2
                    color: pm.bgColor
                    border.width: 1
                    border.color: pm.borderColor
                    scale: 0.94

                    Behavior on scale {
                        NumberAnimation { duration: 180; easing.type: Easing.OutExpo }
                    }

                    MouseArea { anchors.fill: parent }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 16

                        Repeater {
                            model: pm.styleCatalog

                            delegate: Rectangle {
                                id: sCard
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                readonly property bool selected: index === pm.pickerIndex
                                readonly property bool isCurrent: modelData.id === pm.activeStyle

                                radius: 12
                                color: selected ? pm.cardBg : "#CC0D0D11"
                                border.width: selected ? 1.5 : 1
                                border.color: selected ? pm.accentColor : "#18FFFFFF"
                                scale: selected ? 1.015 : 0.985

                                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                Behavior on border.color { ColorAnimation { duration: 130 } }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 10

                                    // Miniature schematic preview
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 8
                                        color: "#060608"
                                        border.width: 1
                                        border.color: "#16FFFFFF"

                                        // 01 Classic: 6-tile horizontal wlogout strip
                                        Row {
                                            anchors.centerIn: parent
                                            visible: modelData.id === "classic"
                                            spacing: 5

                                            Repeater {
                                                model: 6
                                                delegate: Rectangle {
                                                    width: 34
                                                    height: 44
                                                    radius: 4
                                                    color: index === 5 ? "#30dc2626" : "#141419"
                                                    border.width: 1
                                                    border.color: index === 5 ? "#dc2626" : "#1EFFFFFF"

                                                    Rectangle {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        y: 12
                                                        width: 10
                                                        height: 10
                                                        radius: 5
                                                        color: index === 5 ? "#ef4444" : "#68655f"
                                                    }
                                                    Rectangle {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        y: 30
                                                        width: 18
                                                        height: 3
                                                        radius: 1
                                                        color: "#38FFFFFF"
                                                    }
                                                }
                                            }
                                        }

                                        // 02 Capsule: floating kinetic accordion pill
                                        Rectangle {
                                            anchors.centerIn: parent
                                            visible: modelData.id === "capsule"
                                            width: 214
                                            height: 42
                                            radius: 21
                                            color: "#111116"
                                            border.width: 1
                                            border.color: "#24FFFFFF"

                                            Row {
                                                anchors.centerIn: parent
                                                spacing: 6

                                                Rectangle {
                                                    width: 56
                                                    height: 26
                                                    radius: 13
                                                    color: pm.accentColor

                                                    Rectangle {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        x: 9; width: 8; height: 8; radius: 4
                                                        color: pm.fgOnAccent
                                                    }
                                                    Rectangle {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        x: 22; width: 22; height: 4; radius: 2
                                                        color: pm.fgOnAccent
                                                    }
                                                }

                                                Repeater {
                                                    model: 5
                                                    delegate: Rectangle {
                                                        width: 24
                                                        height: 24
                                                        radius: 12
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        color: "#14FFFFFF"

                                                        Rectangle {
                                                            anchors.centerIn: parent
                                                            width: 7; height: 7; radius: 4
                                                            color: index === 4 ? "#ef4444" : "#8a857e"
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Clean bottom row
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Text {
                                            text: modelData.num
                                            color: sCard.selected ? pm.accentColor : "#5a5752"
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 11
                                            font.bold: true
                                        }

                                        Text {
                                            text: modelData.name
                                            color: sCard.selected ? "#f4f1ea" : "#9e9a93"
                                            font.family: "CaskaydiaCove Nerd Font"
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
