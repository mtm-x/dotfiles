import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick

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

    readonly property var actions: [
        { id: "lock",      label: "Lock",      icon: "󰌾", key: Qt.Key_L, danger: false, cmd: "pidof hyprlock || hyprlock" },
        { id: "suspend",   label: "Sleep",     icon: "󰤄", key: Qt.Key_S, danger: false, cmd: "systemctl suspend" },
        { id: "logout",    label: "Logout",    icon: "󰍃", key: Qt.Key_E, danger: false, cmd: "hyprctl eval 'hl.dispatch(hl.dsp.exit())'" },
        { id: "hibernate", label: "Hibernate", icon: "󰒲", key: Qt.Key_H, danger: false, cmd: "systemctl hibernate" },
        { id: "reboot",    label: "Reboot",    icon: "󰜉", key: Qt.Key_R, danger: false, cmd: "systemctl reboot" },
        { id: "shutdown",  label: "Power",     icon: "󰐥", key: Qt.Key_P, danger: true,  cmd: "systemctl poweroff" }
    ]

    function toggle() {
        if (pm.open) {
            pm.open = false;
            return;
        }
        pm.focusedIdx = 0;
        pm.open = true;
    }

    function close() {
        pm.open = false;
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

    // Minimal Kinetic Accordion Power Capsule (LazyLoaded = 0 KB idle RAM)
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

                // Soft dimmed backdrop
                Rectangle {
                    anchors.fill: parent
                    color: "#78040406"

                    MouseArea {
                        anchors.fill: parent
                        onClicked: pm.close()
                    }
                }

                // Single Floating Smoked-Glass Capsule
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
}
