import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Layouts

Item {
    id: kb

    // Wired directly to NotifyCenter & ShellRoot (0 extra IPC/polling)
    property int unreadCount: 0
    property bool dndActive: false
    signal toggleNotifications()
    signal toggleDnd()
    signal toggleAudio()
    signal toggleClock()
    signal openThemePicker()
    signal toggleTheme()

    property bool barVisible: true

    // Track default PipeWire sink reactively (0 polling)
    PwObjectTracker {
        objects: Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : []
    }

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property int volPct: (sink && sink.audio) ? Math.round(sink.audio.volume * 100) : 0
    readonly property bool volMuted: (sink && sink.audio) ? sink.audio.muted : false

    readonly property var bat: UPower.displayDevice
    readonly property int batPct: (bat && bat.ready) ? Math.round(bat.percentage * 100) : -1
    readonly property bool batCharging: (bat && bat.ready) ? !UPower.onBattery : false

    function toggleBar() {
        kb.barVisible = !kb.barVisible;
    }

    function activePlayer() {
        var list = Mpris.players.values;
        if (!list || list.length === 0) return null;
        for (var i = 0; i < list.length; i++) {
            if (list[i] && list[i].isPlaying) return list[i];
        }
        return list[0];
    }

    function resolveIcon(appClass) {
        if (!appClass) return "";
        var entry = DesktopEntries.heuristicLookup(appClass);
        if (entry && entry.icon)
            return Quickshell.iconPath(entry.icon, true);
        return Quickshell.iconPath(appClass.toLowerCase(), true);
    }

    function setVolumeFraction(frac) {
        if (!kb.sink || !kb.sink.audio) return;
        var v = Math.max(0.0, Math.min(1.0, frac));
        kb.sink.audio.muted = false;
        kb.sink.audio.volume = v;
    }

    function toggleMute() {
        if (!kb.sink || !kb.sink.audio) return;
        kb.sink.audio.muted = !kb.sink.audio.muted;
    }

    function focusWindow(addr) {
        if (!addr) return;
        var a = addr.startsWith("0x") ? addr : ("0x" + addr);
        runProc.command = ["hyprctl", "dispatch", "focuswindow", "address:" + a];
        runProc.running = true;
    }

    function execSh(cmd) {
        runProc.command = ["sh", "-c", cmd];
        runProc.running = true;
    }

    SystemClock {
        id: sysClock
        enabled: kb.barVisible
        precision: SystemClock.Minutes
    }

    function formatTime() {
        var d = sysClock.date || new Date();
        var hh = (d.getHours() < 10 ? "0" : "") + d.getHours();
        var mm = (d.getMinutes() < 10 ? "0" : "") + d.getMinutes();
        return hh + ":" + mm;
    }

    function formatShortDate() {
        var d = sysClock.date || new Date();
        var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        var dd = (d.getDate() < 10 ? "0" : "") + d.getDate();
        return months[d.getMonth()] + " " + dd;
    }

    Process {
        id: runProc
        running: false
    }

    Connections {
        target: Hyprland
        function onActiveToplevelChanged() { Hyprland.refreshToplevels(); }
    }

    Component.onCompleted: {
        Hyprland.refreshToplevels();
    }

    // =====================================================================
    // TOP URUSHI LACQUER & GOLD-SEAM BAR (SUPER + Z TOGGLES VISIBILITY)
    // =====================================================================
    LazyLoader {
        active: kb.barVisible

        Variants {
            model: Quickshell.screens

            delegate: PanelWindow {
                id: barWin
                required property var modelData
                screen: modelData

                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.namespace: "quickshell-kintsugi-bar"
                exclusionMode: ExclusionMode.Normal
                color: "transparent"

                anchors {
                    top: true
                    left: true
                    right: true
                }
                margins {
                    top: 8
                    left: 14
                    right: 14
                }

                implicitHeight: 38

                Item {
                    anchors.fill: parent

                    // ── LEFT CAPSULE: LAUNCHER + LIVE APP ICONS ──
                    Rectangle {
                        id: leftPill
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        radius: 13
                        color: "#D90B0A08"
                        border.width: 1
                        border.color: "#22d4b16a"
                        width: leftRow.implicitWidth + 14

                        RowLayout {
                            id: leftRow
                            anchors.centerIn: parent
                            spacing: 6

                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 26
                                radius: 8
                                color: launchMa.containsMouse ? "#d4b16a" : "#1Fd4b16a"

                                Behavior on color { ColorAnimation { duration: 140 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "✦"
                                    color: launchMa.containsMouse ? "#0b0a08" : "#e8cf9a"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                MouseArea {
                                    id: launchMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(ev) {
                                        if (ev.button === Qt.RightButton)
                                            kb.execSh("~/.config/wlogout/logout-simple.sh");
                                        else if (ev.button === Qt.MiddleButton)
                                            kb.openThemePicker();
                                        else
                                            kb.execSh("pkill -x rofi || rofi -show drun");
                                    }
                                }
                            }

                            Rectangle {
                                visible: Hyprland.toplevels.values.length > 0
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: 14
                                color: "#26d4b16a"
                            }

                            Repeater {
                                model: Hyprland.toplevels.values

                                delegate: Item {
                                    id: winItem
                                    readonly property var ipcObj: modelData ? (modelData.lastIpcObject || {}) : {}
                                    readonly property string cls: ipcObj.class || ipcObj.initialClass || ""
                                    readonly property string ico: kb.resolveIcon(cls)
                                    readonly property bool focused: modelData ? modelData.activated : false
                                    readonly property bool valid: modelData && modelData.workspace && modelData.workspace.id > 0

                                    visible: valid
                                    Layout.preferredWidth: valid ? 28 : 0
                                    Layout.preferredHeight: 28

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 8
                                        color: winItem.focused ? "#1Fd4b16a" : (winMa.containsMouse ? "#14FFFFFF" : "transparent")
                                        Behavior on color { ColorAnimation { duration: 130 } }

                                        IconImage {
                                            anchors.centerIn: parent
                                            visible: winItem.ico !== ""
                                            source: winItem.ico
                                            implicitSize: 18
                                            opacity: winItem.focused ? 1.0 : (winMa.containsMouse ? 0.92 : 0.58)
                                            mipmap: true
                                            Behavior on opacity { NumberAnimation { duration: 130 } }
                                        }

                                        Rectangle {
                                            anchors.bottom: parent.bottom
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.bottomMargin: 2
                                            width: winItem.focused ? 14 : 0
                                            height: 2
                                            radius: 1
                                            color: "#e8cf9a"
                                            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutExpo } }
                                        }

                                        MouseArea {
                                            id: winMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: if (modelData) kb.focusWindow(modelData.address)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ── CENTER KINTSUGI PILL: CLOCK · DATE · LIVE MEDIA ──
                    Rectangle {
                        id: centerIsland
                        anchors.centerIn: parent
                        height: parent.height
                        width: centerRow.implicitWidth + 32
                        radius: 14
                        color: "#E60B0A08"
                        border.width: 1
                        border.color: centerMa.containsMouse ? "#77d4b16a" : "#38d4b16a"

                        Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutExpo } }
                        Behavior on border.color { ColorAnimation { duration: 160 } }

                        Rectangle {
                            anchors.top: parent.top
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(parent.width - 28, 96)
                            height: 2
                            radius: 1
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: "transparent" }
                                GradientStop { position: 0.3; color: "#cfae6b" }
                                GradientStop { position: 0.5; color: "#f3dda8" }
                                GradientStop { position: 0.7; color: "#cfae6b" }
                                GradientStop { position: 1.0; color: "transparent" }
                            }
                        }

                        RowLayout {
                            id: centerRow
                            anchors.centerIn: parent
                            spacing: 10

                            Text {
                                text: kb.formatTime()
                                color: "#f3ece0"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                                font.bold: true
                            }

                            Rectangle {
                                Layout.preferredWidth: 4
                                Layout.preferredHeight: 4
                                radius: 2
                                color: "#d4b16a"
                            }

                            Text {
                                text: kb.formatShortDate()
                                color: "#9e9484"
                                font.family: "Inter"
                                font.pixelSize: 12
                            }

                            RowLayout {
                                id: mediaInline
                                readonly property var pl: kb.activePlayer()
                                visible: pl !== null && (pl.trackTitle || "") !== ""
                                spacing: 7

                                Rectangle {
                                    Layout.preferredWidth: 1
                                    Layout.preferredHeight: 12
                                    color: "#33d4b16a"
                                }

                                ClippingRectangle {
                                    visible: mediaInline.pl && mediaInline.pl.trackArtUrl && mediaInline.pl.trackArtUrl !== ""
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18
                                    radius: 4
                                    color: "#1c1914"

                                    Image {
                                        anchors.fill: parent
                                        source: (mediaInline.pl && mediaInline.pl.trackArtUrl) ? mediaInline.pl.trackArtUrl : ""
                                        fillMode: Image.PreserveAspectCrop
                                        smooth: true
                                    }
                                }

                                Text {
                                    Layout.maximumWidth: 160
                                    text: mediaInline.pl ? (mediaInline.pl.trackTitle || "") : ""
                                    color: (mediaInline.pl && mediaInline.pl.isPlaying) ? "#f3ece0" : "#8e8475"
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        MouseArea {
                            id: centerMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: function(ev) {
                                var pl = kb.activePlayer();
                                if (pl && (pl.trackTitle || "") !== "") {
                                    if (ev.button === Qt.RightButton) pl.next();
                                    else if (ev.button === Qt.MiddleButton) pl.previous();
                                    else pl.togglePlaying();
                                } else {
                                    kb.toggleClock();
                                }
                            }
                        }
                    }

                    // ── RIGHT CAPSULE: AUDIO · BATTERY · THEME · NOTIFY ──
                    Rectangle {
                        id: rightPill
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        radius: 13
                        color: "#D90B0A08"
                        border.width: 1
                        border.color: "#22d4b16a"
                        width: rightRow.implicitWidth + 16

                        RowLayout {
                            id: rightRow
                            anchors.centerIn: parent
                            spacing: 4

                            Rectangle {
                                Layout.preferredWidth: volRow.implicitWidth + 14
                                Layout.preferredHeight: 26
                                radius: 8
                                color: volMa.containsMouse ? "#18d4b16a" : "transparent"

                                Row {
                                    id: volRow
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Text {
                                        text: {
                                            if (kb.volMuted || kb.volPct === 0) return "󰝟";
                                            if (kb.volPct < 35) return "󰕿";
                                            if (kb.volPct < 70) return "󰖀";
                                            return "󰕾";
                                        }
                                        color: kb.volMuted ? "#dc2626" : "#d4b16a"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                    }

                                    Text {
                                        text: kb.volMuted ? "MUTE" : (kb.volPct + "%")
                                        color: kb.volMuted ? "#8e8475" : "#e8e0d2"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 12
                                    }
                                }

                                MouseArea {
                                    id: volMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(ev) {
                                        if (ev.button === Qt.RightButton)
                                            kb.toggleAudio();
                                        else
                                            kb.toggleMute();
                                    }
                                    onWheel: function(w) {
                                        var step = (w.angleDelta.y > 0) ? 0.05 : -0.05;
                                        kb.setVolumeFraction((kb.volPct / 100.0) + step);
                                    }
                                }
                            }

                            Rectangle {
                                visible: kb.batPct >= 0
                                Layout.preferredWidth: batRow.implicitWidth + 12
                                Layout.preferredHeight: 26
                                radius: 8
                                color: "transparent"

                                Row {
                                    id: batRow
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Text {
                                        text: kb.batCharging ? "󰂄" : (kb.batPct < 20 ? "󰁻" : (kb.batPct < 60 ? "󰁿" : "󰁹"))
                                        color: kb.batCharging ? "#e8cf9a" : (kb.batPct <= 15 ? "#dc2626" : "#b8ab96")
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                    }

                                    Text {
                                        text: kb.batPct + "%"
                                        color: kb.batCharging ? "#e8cf9a" : "#e8e0d2"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 12
                                    }
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: 14
                                color: "#26d4b16a"
                            }

                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 26
                                radius: 8
                                color: themeMa.containsMouse ? "#d4b16a" : "transparent"
                                Behavior on color { ColorAnimation { duration: 140 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "金"
                                    color: themeMa.containsMouse ? "#0b0a08" : "#d4b16a"
                                    font.family: "Noto Sans CJK JP"
                                    font.pixelSize: 12
                                    font.bold: true
                                }

                                MouseArea {
                                    id: themeMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(ev) {
                                        if (ev.button === Qt.RightButton)
                                            kb.toggleTheme();
                                        else
                                            kb.openThemePicker();
                                    }
                                }
                            }

                            Rectangle {
                                id: bellPill
                                readonly property bool hasUnread: !kb.dndActive && kb.unreadCount > 0
                                Layout.preferredWidth: bellRow.implicitWidth + 16
                                Layout.preferredHeight: 26
                                radius: 8
                                color: hasUnread ? "#d4b16a" : (bellMa.containsMouse ? "#20d4b16a" : "#12FFFFFF")
                                Behavior on color { ColorAnimation { duration: 150 } }

                                Row {
                                    id: bellRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        text: kb.dndActive ? "󰂛" : (kb.unreadCount > 0 ? "󱅫" : "󰂚")
                                        color: bellPill.hasUnread ? "#0b0a08" : (kb.dndActive ? "#686157" : "#e8e0d2")
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                    }

                                    Text {
                                        visible: bellPill.hasUnread
                                        text: String(kb.unreadCount)
                                        color: "#0b0a08"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 11
                                        font.bold: true
                                    }
                                }

                                MouseArea {
                                    id: bellMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(ev) {
                                        if (ev.button === Qt.RightButton)
                                            kb.toggleDnd();
                                        else
                                            kb.toggleNotifications();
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
