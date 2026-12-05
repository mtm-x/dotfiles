import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.UPower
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
    property int armedIdx: -1
    property real armProgress: 0.0
    property string userHost: ""
    property string uptimeStr: ""

    readonly property string themeMark: themeId === "kintsugi" ? "金" : (themeId === "monolith" ? "零" : "墨")

    readonly property var bat: UPower.displayDevice
    readonly property int batPct: (bat && bat.ready) ? Math.round(bat.percentage * 100) : -1
    readonly property bool batCharging: (bat && bat.ready) ? !UPower.onBattery : false

    readonly property var topActions: [
        { idx: 0, id: "lock",      label: "Lock",      icon: "󰌾", key: "L", danger: false, cmd: "pidof hyprlock || hyprlock" },
        { idx: 1, id: "suspend",   label: "Sleep",     icon: "󰤄", key: "S", danger: false, cmd: "systemctl suspend" },
        { idx: 2, id: "logout",    label: "Logout",    icon: "󰍃", key: "E", danger: false, cmd: "hyprctl eval 'hl.dispatch(hl.dsp.exit())'" },
        { idx: 3, id: "hibernate", label: "Hibernate", icon: "󰒲", key: "H", danger: false, cmd: "systemctl hibernate" }
    ]

    readonly property var bottomActions: [
        { idx: 4, id: "reboot",   label: "Reboot",    confirmLabel: "Confirm Reboot",    icon: "󰜉", key: "R", tone: "#f59e0b", toneDim: "#26f59e0b", danger: true, cmd: "systemctl reboot" },
        { idx: 5, id: "shutdown", label: "Power Off", confirmLabel: "Confirm Power Off", icon: "󰐥", key: "P", tone: "#ef4444", toneDim: "#28ef4444", danger: true, cmd: "systemctl poweroff" }
    ]

    function allAction(idx) {
        if (idx >= 0 && idx < 4) return topActions[idx];
        if (idx === 4) return bottomActions[0];
        if (idx === 5) return bottomActions[1];
        return null;
    }

    SystemClock {
        id: pmClock
        enabled: pm.open
        precision: SystemClock.Minutes
    }

    function formatTime() {
        var d = pmClock.date || new Date();
        var hh = (d.getHours() < 10 ? "0" : "") + d.getHours();
        var mm = (d.getMinutes() < 10 ? "0" : "") + d.getMinutes();
        return hh + ":" + mm;
    }

    function formatDate() {
        var d = pmClock.date || new Date();
        var days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
        var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        return days[d.getDay()] + " · " + months[d.getMonth()] + " " + d.getDate();
    }

    function toggle() {
        if (pm.open) {
            pm.close();
            return;
        }
        pm.focusedIdx = 0;
        pm.armedIdx = -1;
        pm.armProgress = 0.0;
        armResetTimer.stop();
        infoProc.running = true;
        pm.open = true;
    }

    function close() {
        pm.open = false;
        pm.armedIdx = -1;
        pm.armProgress = 0.0;
        armResetTimer.stop();
    }

    function triggerIdx(idx) {
        var act = allAction(idx);
        if (!act) return;
        pm.focusedIdx = idx;

        if (act.danger && pm.armedIdx !== idx) {
            pm.armedIdx = idx;
            pm.armProgress = 1.0;
            armResetTimer.restart();
            return;
        }

        pm.close();
        execProc.command = ["sh", "-c", act.cmd];
        execProc.running = true;
    }

    Timer {
        id: armResetTimer
        interval: 40
        repeat: true
        onTriggered: {
            pm.armProgress -= (40.0 / 3200.0);
            if (pm.armProgress <= 0) {
                pm.armedIdx = -1;
                pm.armProgress = 0.0;
                stop();
            }
        }
    }

    Process {
        id: execProc
        running: false
    }

    Process {
        id: infoProc
        running: false
        command: [
            "sh", "-c",
            "u=\"$(whoami)@$(cat /etc/hostname 2>/dev/null || uname -n)\"; " +
            "up=\"$(awk '{s=int($1); d=int(s/86400); h=int((s%86400)/3600); m=int((s%3600)/60); if(d>0) printf \"%dd %dh\",d,h; else if(h>0) printf \"%dh %dm\",h,m; else printf \"%dm\",m}' /proc/uptime)\"; " +
            "printf '%s\\t%s\\n' \"$u\" \"$up\""
        ]
        stdout: SplitParser {
            onRead: function(line) {
                var t = line.indexOf("\t");
                if (t > 0) {
                    pm.userHost = line.substring(0, t);
                    pm.uptimeStr = "up " + line.substring(t + 1);
                }
            }
        }
    }

    // =====================================================================
    // BESPOKE QUICKSHELL POWER CONSOLE (LAZYLOADED = 0 KB IDLE RAM)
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
                id: pmStage
                anchors.fill: parent
                focus: true
                opacity: 0

                Component.onCompleted: {
                    opacity = 1;
                    consoleCard.scale = 1.0;
                }

                Behavior on opacity {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                Keys.onEscapePressed: {
                    if (pm.armedIdx !== -1) {
                        pm.armedIdx = -1;
                        pm.armProgress = 0.0;
                        armResetTimer.stop();
                    } else {
                        pm.close();
                    }
                }
                Keys.onReturnPressed: pm.triggerIdx(pm.focusedIdx)
                Keys.onEnterPressed: pm.triggerIdx(pm.focusedIdx)
                Keys.onTabPressed: pm.focusedIdx = (pm.focusedIdx + 1) % 6
                Keys.onBacktabPressed: pm.focusedIdx = (pm.focusedIdx + 5) % 6
                Keys.onLeftPressed: {
                    if (pm.focusedIdx < 4) pm.focusedIdx = (pm.focusedIdx + 3) % 4;
                    else pm.focusedIdx = (pm.focusedIdx === 4) ? 5 : 4;
                }
                Keys.onRightPressed: {
                    if (pm.focusedIdx < 4) pm.focusedIdx = (pm.focusedIdx + 1) % 4;
                    else pm.focusedIdx = (pm.focusedIdx === 4) ? 5 : 4;
                }
                Keys.onDownPressed: {
                    if (pm.focusedIdx < 2) pm.focusedIdx = 4;
                    else if (pm.focusedIdx < 4) pm.focusedIdx = 5;
                    else pm.focusedIdx = (pm.focusedIdx === 4) ? 0 : 2;
                }
                Keys.onUpPressed: {
                    if (pm.focusedIdx === 4) pm.focusedIdx = 0;
                    else if (pm.focusedIdx === 5) pm.focusedIdx = 2;
                    else pm.focusedIdx = (pm.focusedIdx < 2) ? 4 : 5;
                }
                Keys.onPressed: function(ev) {
                    if (ev.key === Qt.Key_L) { pm.triggerIdx(0); ev.accepted = true; }
                    else if (ev.key === Qt.Key_S) { pm.triggerIdx(1); ev.accepted = true; }
                    else if (ev.key === Qt.Key_E) { pm.triggerIdx(2); ev.accepted = true; }
                    else if (ev.key === Qt.Key_H) { pm.triggerIdx(3); ev.accepted = true; }
                    else if (ev.key === Qt.Key_R) { pm.triggerIdx(4); ev.accepted = true; }
                    else if (ev.key === Qt.Key_P) { pm.triggerIdx(5); ev.accepted = true; }
                }

                // Dimmed click-outside scrim
                Rectangle {
                    anchors.fill: parent
                    color: "#80040406"

                    MouseArea {
                        anchors.fill: parent
                        onClicked: pm.close()
                    }
                }

                // Centered Precision Power Console
                Rectangle {
                    id: consoleCard
                    anchors.centerIn: parent
                    width: 610
                    height: 332
                    radius: pm.panelRadius + 6
                    color: pm.bgColor
                    border.width: 1
                    border.color: pm.borderColor
                    scale: 0.93

                    Behavior on scale {
                        NumberAnimation { duration: 180; easing.type: Easing.OutExpo }
                    }

                    // Theme-synced luminous top crown
                    Rectangle {
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 220
                        height: 2
                        radius: 1
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 0.35; color: pm.accentColor }
                            GradientStop { position: 0.65; color: pm.accentAlt }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }

                    // Absorb interior clicks
                    MouseArea { anchors.fill: parent }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 22
                        spacing: 16

                        // ── TOP TELEMETRY & IDENTITY STRIP ──
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 14

                            // Theme Kanji Seal
                            Rectangle {
                                Layout.preferredWidth: 40
                                Layout.preferredHeight: 40
                                radius: pm.panelRadius - 2
                                color: pm.accentAura
                                border.width: 1
                                border.color: pm.accentColor

                                Text {
                                    anchors.centerIn: parent
                                    text: pm.themeMark
                                    color: pm.accentColor
                                    font.family: "Noto Sans CJK JP"
                                    font.pixelSize: 16
                                    font.bold: true
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    text: pm.userHost !== "" ? pm.userHost : "session"
                                    color: "#f3ece0"
                                    font.family: "CaskaydiaCove Nerd Font"
                                    font.pixelSize: 13
                                    font.bold: true
                                }

                                Text {
                                    text: pm.uptimeStr !== "" ? (pm.formatDate() + "  ·  " + pm.uptimeStr) : pm.formatDate()
                                    color: "#7a756f"
                                    font.family: "CaskaydiaCove Nerd Font"
                                    font.pixelSize: 11
                                }
                            }

                            // Battery pill (if present)
                            Rectangle {
                                visible: pm.batPct >= 0
                                Layout.preferredWidth: batPillRow.implicitWidth + 16
                                Layout.preferredHeight: 28
                                radius: 14
                                color: "#12FFFFFF"
                                border.width: 1
                                border.color: "#16FFFFFF"

                                Row {
                                    id: batPillRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    Text {
                                        text: pm.batCharging ? "󰂄" : "󰁹"
                                        color: pm.batCharging ? "#4ade80" : pm.accentColor
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 12
                                    }
                                    Text {
                                        text: pm.batPct + "%"
                                        color: "#dcd6cc"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 11
                                        font.bold: true
                                    }
                                }
                            }

                            // Crisp editorial time
                            Text {
                                text: pm.formatTime()
                                color: "#f3ece0"
                                font.family: "CaskaydiaCove Nerd Font"
                                font.pixelSize: 22
                                font.bold: true
                            }
                        }

                        // Subtle hairline divider
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: "#14FFFFFF"
                        }

                        // ── ROW 1: 4 TACTILE SESSION PILLARS (LOCK · SLEEP · LOGOUT · HIBERNATE) ──
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 118
                            spacing: 12

                            Repeater {
                                model: pm.topActions

                                delegate: Rectangle {
                                    id: topTile
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    readonly property bool active: pm.focusedIdx === modelData.idx || tileMa.containsMouse

                                    radius: pm.panelRadius
                                    color: active ? pm.accentAura : pm.cardBg
                                    border.width: active ? 1.5 : 1
                                    border.color: active ? pm.accentColor : "#16FFFFFF"
                                    scale: active ? 1.03 : 1.0

                                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                    Behavior on color { ColorAnimation { duration: 130 } }
                                    Behavior on border.color { ColorAnimation { duration: 130 } }

                                    // Keycap indicator top-right
                                    Rectangle {
                                        anchors.top: parent.top
                                        anchors.right: parent.right
                                        anchors.margins: 8
                                        width: 19
                                        height: 19
                                        radius: 5
                                        color: topTile.active ? pm.accentColor : "#12FFFFFF"

                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.key
                                            color: topTile.active ? pm.fgOnAccent : "#6e6a64"
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 10
                                            font.bold: true
                                        }
                                    }

                                    ColumnLayout {
                                        anchors.centerIn: parent
                                        spacing: 10

                                        // Circular icon well
                                        Rectangle {
                                            Layout.alignment: Qt.AlignHCenter
                                            Layout.preferredWidth: 46
                                            Layout.preferredHeight: 46
                                            radius: 23
                                            color: topTile.active ? pm.accentColor : "#12FFFFFF"

                                            Behavior on color { ColorAnimation { duration: 140 } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData.icon
                                                color: topTile.active ? pm.fgOnAccent : "#e4dfd6"
                                                font.family: "CaskaydiaCove Nerd Font"
                                                font.pixelSize: 20
                                            }
                                        }

                                        Text {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: modelData.label
                                            color: topTile.active ? "#f3ece0" : "#9c968d"
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 12
                                            font.bold: topTile.active
                                        }
                                    }

                                    MouseArea {
                                        id: tileMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: pm.focusedIdx = modelData.idx
                                        onClicked: pm.triggerIdx(modelData.idx)
                                    }
                                }
                            }
                        }

                        // ── ROW 2: 2 WIDE ARMED POWER BARS (REBOOT · POWER OFF) ──
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 68
                            spacing: 12

                            Repeater {
                                model: pm.bottomActions

                                delegate: Rectangle {
                                    id: botBar
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    readonly property bool active: pm.focusedIdx === modelData.idx || botMa.containsMouse
                                    readonly property bool armed: pm.armedIdx === modelData.idx

                                    radius: pm.panelRadius
                                    color: armed ? modelData.tone : (active ? modelData.toneDim : pm.cardBg)
                                    border.width: (active || armed) ? 1.5 : 1
                                    border.color: (active || armed) ? modelData.tone : "#16FFFFFF"
                                    scale: (active || armed) ? 1.02 : 1.0
                                    clip: true

                                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                    Behavior on border.color { ColorAnimation { duration: 140 } }

                                    // Armed auto-cancel countdown bar along bottom
                                    Rectangle {
                                        visible: botBar.armed
                                        anchors.left: parent.left
                                        anchors.bottom: parent.bottom
                                        height: 3
                                        width: Math.max(0, Math.round(parent.width * pm.armProgress))
                                        color: "#BB09090b"
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        spacing: 12

                                        Rectangle {
                                            Layout.preferredWidth: 38
                                            Layout.preferredHeight: 38
                                            radius: 19
                                            color: botBar.armed ? "#2809090b" : (botBar.active ? modelData.tone : "#12FFFFFF")

                                            Behavior on color { ColorAnimation { duration: 140 } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData.icon
                                                color: (botBar.armed || botBar.active) ? "#09090b" : modelData.tone
                                                font.family: "CaskaydiaCove Nerd Font"
                                                font.pixelSize: 18
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: botBar.armed ? modelData.confirmLabel : modelData.label
                                            color: botBar.armed ? "#09090b" : (botBar.active ? "#f3ece0" : "#b8b2a8")
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 13
                                            font.bold: true
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: 22
                                            Layout.preferredHeight: 22
                                            radius: 6
                                            color: botBar.armed ? "#2609090b" : (botBar.active ? modelData.tone : "#12FFFFFF")

                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData.key
                                                color: (botBar.armed || botBar.active) ? "#09090b" : "#6e6a64"
                                                font.family: "CaskaydiaCove Nerd Font"
                                                font.pixelSize: 10
                                                font.bold: true
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: botMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: pm.focusedIdx = modelData.idx
                                        onClicked: pm.triggerIdx(modelData.idx)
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
