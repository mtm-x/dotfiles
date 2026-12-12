import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Layouts

Item {
    id: nb

    property int unreadCount: 0
    property bool dndActive: false
    property bool noPopupsActive: false
    property bool caffeineActive: false
    property string focusLabel: ""
    property bool focusRunning: false

    signal toggleNotifications()
    signal toggleDnd()
    signal toggleCaffeine()
    signal toggleFocus()
    signal toggleFocusRun()
    signal toggleAudio()
    signal toggleWifi()
    signal toggleClock()
    signal toggleMusic()
    signal openThemePicker()
    signal toggleTheme()
    signal openTrayMenu(var trayItem, int anchorX)
    signal mediaHoverEnter(var targetScreen, int anchorX, int barBottomY)
    signal mediaHoverExit()

    property bool barVisible: true

    PwObjectTracker {
        objects: Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : []
    }

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property int volPct: (sink && sink.audio) ? Math.round(sink.audio.volume * 100) : 0
    readonly property bool volMuted: (sink && sink.audio) ? sink.audio.muted : false

    readonly property var bat: UPower.displayDevice
    readonly property int batPct: (bat && bat.ready) ? Math.round(bat.percentage * 100) : -1
    readonly property bool batCharging: (bat && bat.ready) ? !UPower.onBattery : false
    readonly property bool batPlugged: batCharging && batPct >= 98

    readonly property var netInfo: {
        var devs = Networking.devices ? Networking.devices.values : [];
        var wifiDev = null;
        for (var i = 0; i < devs.length; i++) {
            var d = devs[i];
            if (!d) continue;
            if (d.type === DeviceType.Wired && d.connected)
                return { icon: "󰈀", connected: true };
            if (d.type === DeviceType.Wifi)
                wifiDev = d;
        }
        if (wifiDev && Networking.wifiEnabled && wifiDev.connected) {
            var nets = wifiDev.networks ? wifiDev.networks.values : [];
            var pct = 75;
            for (var j = 0; j < nets.length; j++) {
                if (nets[j] && nets[j].connected) {
                    var s = nets[j].signalStrength;
                    pct = (s <= 1.0) ? Math.round(s * 100) : Math.round(s);
                    break;
                }
            }
            var ico = "󰤨";
            if (pct < 20) ico = "󰤯";
            else if (pct < 40) ico = "󰤟";
            else if (pct < 65) ico = "󰤢";
            else if (pct < 85) ico = "󰤥";
            return { icon: ico, connected: true };
        }
        return { icon: "󰤭", connected: false };
    }

    function toggleBar() {
        nb.barVisible = !nb.barVisible;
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
        // Custom kitty classes (session-manager kitty-ws-N, scratchpads) -> kitty icon
        appClass = /^(kitty-ws-.+|kitty-session.*|floating-kitty|cliamp-scratchpad|bluetui-window|nmtui-window|tty-clock-window)$/i.test(appClass) ? "kitty" : appClass;
        var entry = DesktopEntries.heuristicLookup(appClass);
        if (entry && entry.icon)
            return Quickshell.iconPath(entry.icon, true);
        return Quickshell.iconPath(appClass.toLowerCase(), true);
    }

    function volIcon() {
        if (nb.volMuted || nb.volPct === 0) return "󰝟";
        if (nb.volPct < 35) return "󰕿";
        if (nb.volPct < 70) return "󰖀";
        return "󰕾";
    }

    function batIcon() {
        if (nb.batPlugged) return "󰚥";
        if (nb.batCharging) return "󰂄";
        var icons = ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"];
        return icons[Math.max(0, Math.min(10, Math.floor(nb.batPct / 10)))];
    }

    function setVolumeFraction(frac) {
        if (!nb.sink || !nb.sink.audio) return;
        nb.sink.audio.muted = false;
        nb.sink.audio.volume = Math.max(0.0, Math.min(1.0, frac));
    }

    function toggleMute() {
        if (!nb.sink || !nb.sink.audio) return;
        nb.sink.audio.muted = !nb.sink.audio.muted;
    }

    function focusWorkspace(wsId) {
        runProc.command = ["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({ workspace = " + wsId + " }))"];
        runProc.running = true;
    }

    function execSh(cmd) {
        runProc.command = ["sh", "-c", cmd];
        runProc.running = true;
    }

    function workspaceOccupied(id) {
        var ws = Hyprland.workspaces ? Hyprland.workspaces.values : [];
        for (var i = 0; i < ws.length; i++) {
            if (ws[i] && ws[i].id === id) return true;
        }
        return false;
    }

    function workspaceActive(id) {
        return Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id === id;
    }

    readonly property var activeWinInfo: {
        var t = Hyprland.activeToplevel;
        if (!t) return { icon: "", title: "" };
        var ipc = t.lastIpcObject || {};
        var cls = ipc.class || ipc.initialClass || (t.wayland ? (t.wayland.appId || "") : "");
        var title = t.title || cls || "";
        if (title.length > 36) title = title.slice(0, 35) + "…";
        return { icon: nb.resolveIcon(cls), title: title };
    }

    SystemClock {
        id: sysClock
        enabled: nb.barVisible
        precision: SystemClock.Minutes
    }

    function formatTime() {
        var d = sysClock.date || new Date();
        var hh = (d.getHours() < 10 ? "0" : "") + d.getHours();
        var mm = (d.getMinutes() < 10 ? "0" : "") + d.getMinutes();
        return hh + ":" + mm;
    }

    function formatDate() {
        var d = sysClock.date || new Date();
        var days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
        var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        var dd = (d.getDate() < 10 ? "0" : "") + d.getDate();
        return days[d.getDay()] + ", " + months[d.getMonth()] + " " + dd;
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
        Hyprland.refreshWorkspaces();
    }

    LazyLoader {
        active: nb.barVisible

        Variants {
            model: Quickshell.screens

            delegate: PanelWindow {
                id: nordWin
                required property var modelData
                screen: modelData

                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.namespace: "quickshell-topbar"
                exclusionMode: ExclusionMode.Auto
                color: "transparent"

                anchors {
                    top: true
                    left: true
                    right: true
                }
                margins {
                    top: 0
                    left: 0
                    right: 0
                }
                implicitHeight: 36

                Rectangle {
                    anchors.fill: parent
                    color: "#DE0F131A"

                    // Frost bottom hairline
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: "#22A8C7E0"
                    }

                    // LEFT: Launcher + Kinetic Workspaces + Active Window Title
                    RowLayout {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 1
                        spacing: 10

                        // Frost launcher mark
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 24
                            radius: 7
                            color: nLaunchMa.containsMouse ? "#7aa2c4" : "#18A8C7E0"
                            Behavior on color { ColorAnimation { duration: 140 } }

                            Text {
                                anchors.centerIn: parent
                                text: "✦"
                                color: nLaunchMa.containsMouse ? "#0f131a" : "#a8c7e0"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: nLaunchMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) nb.execSh("~/.config/wlogout/logout-simple.sh");
                                    else if (ev.button === Qt.MiddleButton) nb.openThemePicker();
                                    else nb.execSh("qs -c switcher ipc call launcher toggle");
                                }
                            }
                        }

                        // Kinetic Workspace Dots-to-Pills (1..6)
                        Row {
                            spacing: 6

                            Repeater {
                                model: [1, 2, 3, 4, 5, 6]

                                delegate: Item {
                                    required property int modelData
                                    readonly property bool act: nb.workspaceActive(modelData)
                                    readonly property bool occ: nb.workspaceOccupied(modelData)
                                    width: act ? 26 : 16
                                    height: 24
                                    Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutExpo } }

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: parent.act ? 24 : (parent.occ ? 8 : 5)
                                        height: parent.act ? 8 : (parent.occ ? 8 : 5)
                                        radius: 4
                                        color: parent.act ? "#7aa2c4" : (parent.occ ? "#8ea4ba" : "#2EA8C7E0")
                                        Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutExpo } }
                                        Behavior on color { ColorAnimation { duration: 140 } }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: nb.focusWorkspace(modelData)
                                    }
                                }
                            }
                        }

                        // Subtle divider + Active Window
                        Rectangle {
                            visible: nb.activeWinInfo.title !== ""
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 14
                            color: "#22A8C7E0"
                        }

                        Row {
                            visible: nb.activeWinInfo.title !== ""
                            spacing: 7

                            IconImage {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: nb.activeWinInfo.icon !== ""
                                source: nb.activeWinInfo.icon
                                implicitSize: 16
                                mipmap: true
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: nb.activeWinInfo.title
                                color: "#c2d0de"
                                font.family: "Inter"
                                font.pixelSize: 12
                            }
                        }
                    }

                    // CENTER: Frosted Clock Pill
                    Rectangle {
                        anchors.centerIn: parent
                        height: 26
                        width: nClockRow.implicitWidth + 24
                        radius: 8
                        color: nClockMa.containsMouse ? "#1CA8C7E0" : "#10A8C7E0"
                        border.width: 1
                        border.color: "#1CA8C7E0"
                        Behavior on color { ColorAnimation { duration: 140 } }

                        Row {
                            id: nClockRow
                            anchors.centerIn: parent
                            spacing: 9

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: nb.formatTime()
                                color: "#e5ecf4"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                                font.bold: true
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: nb.formatDate()
                                color: "#8fa3b8"
                                font.family: "Inter"
                                font.pixelSize: 12
                            }
                        }

                        MouseArea {
                            id: nClockMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: nb.toggleClock()
                        }
                    }

                    // RIGHT: Media · Volume · Network · Battery · Theme · Notify
                    RowLayout {
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 1
                        spacing: 4

                        // Auto-hiding MPRIS chip
                        Rectangle {
                            id: nMediaChip
                            readonly property var pl: nb.activePlayer()
                            readonly property bool active: pl !== null && (pl.trackTitle || "") !== ""
                            visible: active
                            Layout.preferredWidth: active ? Math.min(200, nMediaTxt.implicitWidth + 20) : 0
                            Layout.preferredHeight: 24
                            radius: 7
                            color: nMediaMa.containsMouse ? "#1CA8C7E0" : "#10A8C7E0"

                            Text {
                                id: nMediaTxt
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, 180)
                                text: nMediaChip.active ? ((nMediaChip.pl.isPlaying ? "♪ " : "‖ ") + nMediaChip.pl.trackTitle) : ""
                                color: (nMediaChip.pl && nMediaChip.pl.isPlaying) ? "#e5ecf4" : "#8fa3b8"
                                font.family: "Inter"
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }

                            MouseArea {
                                id: nMediaMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onEntered: {
                                    if (!nMediaChip.active) return;
                                    var p = nMediaChip.mapToItem(null, Math.round(nMediaChip.width / 2), 0);
                                    nb.mediaHoverEnter(nordWin.modelData, nordWin.margins.left + Math.round(p.x), nordWin.margins.top + nordWin.implicitHeight);
                                }
                                onExited: nb.mediaHoverExit()
                                onClicked: function(ev) {
                                    var pl = nMediaChip.pl;
                                    if (ev.button === Qt.RightButton) { if (pl) pl.next(); }
                                    else if (ev.button === Qt.MiddleButton) { if (pl) pl.togglePlaying(); }
                                    else nb.toggleMusic();
                                }
                            }
                        }

                        // Volume
                        Rectangle {
                            Layout.preferredWidth: nVolRow.implicitWidth + 14
                            Layout.preferredHeight: 24
                            radius: 7
                            color: nVolMa.containsMouse ? "#18A8C7E0" : "transparent"

                            Row {
                                id: nVolRow
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: nb.volIcon()
                                    color: nb.volMuted ? "#d1777f" : "#a8c7e0"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: !nb.volMuted
                                    text: nb.volPct + "%"
                                    color: "#cfd9e5"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }
                            }

                            MouseArea {
                                id: nVolMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) nb.toggleAudio();
                                    else nb.toggleMute();
                                }
                                onWheel: function(w) {
                                    nb.setVolumeFraction((nb.volPct / 100.0) + (w.angleDelta.y > 0 ? 0.05 : -0.05));
                                }
                            }
                        }

                        // Network
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 24
                            radius: 7
                            color: nNetMa.containsMouse ? "#18A8C7E0" : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: nb.netInfo.icon
                                color: nb.netInfo.connected ? "#a8c7e0" : "#5e6d80"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: nNetMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) nb.execSh("nm-connection-editor");
                                    else nb.toggleWifi();
                                }
                            }
                        }

                        // Battery
                        Rectangle {
                            readonly property bool crit: !nb.batCharging && nb.batPct >= 0 && nb.batPct <= 12
                            readonly property bool warn: !nb.batCharging && nb.batPct > 12 && nb.batPct <= 25
                            visible: nb.batPct >= 0
                            Layout.preferredWidth: nBatRow.implicitWidth + 14
                            Layout.preferredHeight: 24
                            radius: 7
                            color: crit ? "#d1777f" : "transparent"

                            Row {
                                id: nBatRow
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: nb.batIcon()
                                    color: parent.parent.crit ? "#0f131a" : (nb.batCharging ? "#8fbc9b" : (parent.parent.warn ? "#d9b97e" : "#a8c7e0"))
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: nb.batPct + "%"
                                    color: parent.parent.crit ? "#0f131a" : (nb.batCharging ? "#8fbc9b" : (parent.parent.warn ? "#d9b97e" : "#cfd9e5"))
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }
                            }
                        }

                        // Live Pomodoro Countdown (auto-hides when idle)
                        Rectangle {
                            visible: nb.focusLabel !== ""
                            Layout.preferredWidth: visible ? (nFocRow.implicitWidth + 14) : 0
                            Layout.preferredHeight: 24
                            radius: 7
                            color: nb.focusRunning ? "#7aa2c4" : "#18A8C7E0"

                            Row {
                                id: nFocRow
                                anchors.centerIn: parent
                                spacing: 5
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰔟"
                                    color: nb.focusRunning ? "#0f131a" : "#a8c7e0"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: nb.focusLabel
                                    color: nb.focusRunning ? "#0f131a" : "#e5ecf4"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) nb.toggleFocusRun();
                                    else nb.toggleFocus();
                                }
                            }
                        }

                        // Caffeine Toggle
                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 24
                            radius: 7
                            color: nb.caffeineActive ? "#7aa2c4" : (nCafMa.containsMouse ? "#18A8C7E0" : "transparent")
                            Behavior on color { ColorAnimation { duration: 130 } }

                            Text {
                                anchors.centerIn: parent
                                text: nb.caffeineActive ? "󰅶" : "󰛊"
                                color: nb.caffeineActive ? "#0f131a" : (nCafMa.containsMouse ? "#e5ecf4" : "#6c7d94")
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: nCafMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: nb.toggleCaffeine()
                            }
                        }

                        // System Tray (background apps)
                        TrayStrip {
                            dividerColor: "#22A8C7E0"
                            hoverBg: "#18A8C7E0"
                            activeBg: "#28A8C7E0"
                            accentColor: "#a8c7e0"
                            textColor: "#cfd9e5"
                            pillRadius: 7
                            itemWidth: 24
                            itemHeight: 24
                            onOpenMenu: function(item, ax) { nb.openTrayMenu(item, ax); }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 14
                            color: "#22A8C7E0"
                        }

                        // Theme Mark 霜
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 24
                            radius: 7
                            color: nThemeMa.containsMouse ? "#7aa2c4" : "transparent"
                            Behavior on color { ColorAnimation { duration: 140 } }

                            Text {
                                anchors.centerIn: parent
                                text: "霜"
                                color: nThemeMa.containsMouse ? "#0f131a" : "#7aa2c4"
                                font.family: "Noto Sans CJK JP"
                                font.pixelSize: 12
                                font.bold: true
                            }

                            MouseArea {
                                id: nThemeMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) nb.toggleTheme();
                                    else nb.openThemePicker();
                                }
                            }
                        }

                        // Notification Bell
                        Rectangle {
                            id: nBell
                            readonly property bool hasUnread: !nb.dndActive && nb.unreadCount > 0
                            Layout.preferredWidth: nBellRow.implicitWidth + 16
                            Layout.preferredHeight: 24
                            radius: 7
                            color: hasUnread ? "#7aa2c4" : (nBellMa.containsMouse ? "#20A8C7E0" : "#10A8C7E0")
                            Behavior on color { ColorAnimation { duration: 140 } }

                            Row {
                                id: nBellRow
                                anchors.centerIn: parent
                                spacing: 4

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: nb.dndActive ? "󰂛" : (nb.noPopupsActive ? "󰂟" : (nb.unreadCount > 0 ? "󱅫" : "󰂚"))
                                    color: nBell.hasUnread ? "#0f131a" : (nb.dndActive ? "#5e6d80" : "#cfd9e5")
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: nBell.hasUnread
                                    text: String(nb.unreadCount)
                                    color: "#0f131a"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                id: nBellMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) nb.toggleDnd();
                                    else nb.toggleNotifications();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
