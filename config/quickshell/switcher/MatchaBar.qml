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
    id: mb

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
        mb.barVisible = !mb.barVisible;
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
        if (mb.volMuted || mb.volPct === 0) return "󰝟";
        if (mb.volPct < 35) return "󰕿";
        if (mb.volPct < 70) return "󰖀";
        return "󰕾";
    }

    function batIcon() {
        if (mb.batPlugged) return "󰚥";
        if (mb.batCharging) return "󰂄";
        var icons = ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"];
        return icons[Math.max(0, Math.min(10, Math.floor(mb.batPct / 10)))];
    }

    function setVolumeFraction(frac) {
        if (!mb.sink || !mb.sink.audio) return;
        mb.sink.audio.muted = false;
        mb.sink.audio.volume = Math.max(0.0, Math.min(1.0, frac));
    }

    function toggleMute() {
        if (!mb.sink || !mb.sink.audio) return;
        mb.sink.audio.muted = !mb.sink.audio.muted;
    }

    function normalizeAddr(addr) {
        if (!addr) return "";
        return addr.startsWith("0x") ? addr : ("0x" + addr);
    }

    function focusWindow(addr) {
        var a = normalizeAddr(addr);
        if (!a) return;
        runProc.command = ["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({ window = 'address:" + a + "' }))"];
        runProc.running = true;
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

    SystemClock {
        id: sysClock
        enabled: mb.barVisible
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
        Hyprland.refreshWorkspaces();
    }

    LazyLoader {
        active: mb.barVisible

        Variants {
            model: Quickshell.screens

            delegate: PanelWindow {
                id: matchaWin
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
                    top: 8
                    left: 16
                    right: 16
                }
                implicitHeight: 38

                Rectangle {
                    anchors.fill: parent
                    radius: 15
                    color: "#E4111613"
                    border.width: 1
                    border.color: "#268FB596"

                    // Subtle top edge highlight
                    Rectangle {
                        anchors.top: parent.top
                        anchors.topMargin: 1
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 18
                        anchors.rightMargin: 18
                        height: 1
                        color: "#18A9CCAE"
                    }

                    // LEFT: Launcher + Numbered Minimal Workspaces
                    RowLayout {
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 28
                            radius: 9
                            color: mLaunchMa.containsMouse ? "#8fb596" : "#1C8FB596"
                            Behavior on color { ColorAnimation { duration: 140 } }

                            Text {
                                anchors.centerIn: parent
                                text: "✦"
                                color: mLaunchMa.containsMouse ? "#111613" : "#a9ccae"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: mLaunchMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) mb.execSh("~/.config/wlogout/logout-simple.sh");
                                    else if (ev.button === Qt.MiddleButton) mb.openThemePicker();
                                    else mb.execSh("qs -c switcher ipc call launcher toggle");
                                }
                            }
                        }

                        Row {
                            spacing: 4

                            Repeater {
                                model: [1, 2, 3, 4, 5]

                                delegate: Rectangle {
                                    required property int modelData
                                    readonly property bool act: mb.workspaceActive(modelData)
                                    readonly property bool occ: mb.workspaceOccupied(modelData)
                                    width: act ? 28 : 22
                                    height: 24
                                    radius: 7
                                    color: act ? "#8fb596" : (occ ? "#188FB596" : "transparent")
                                    Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutExpo } }
                                    Behavior on color { ColorAnimation { duration: 140 } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: String(modelData)
                                        color: parent.act ? "#111613" : (parent.occ ? "#e6e2d3" : "#5c6b61")
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 11
                                        font.bold: parent.act
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mb.focusWorkspace(modelData)
                                    }
                                }
                            }
                        }
                    }

                    // CENTER: Centered App Icon Dock + Live Media Pill
                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 8

                        RowLayout {
                            spacing: 4

                            Repeater {
                                model: Hyprland.toplevels.values

                                delegate: Item {
                                    id: mWin
                                    readonly property var ipcObj: modelData ? (modelData.lastIpcObject || {}) : {}
                                    readonly property string cls: ipcObj.class || ipcObj.initialClass || ((modelData && modelData.wayland) ? (modelData.wayland.appId || "") : "")
                                    readonly property string ico: mb.resolveIcon(cls)
                                    readonly property bool focused: modelData ? modelData.activated : false
                                    readonly property bool valid: modelData && modelData.workspace && modelData.workspace.id > 0

                                    visible: valid
                                    Layout.preferredWidth: valid ? 32 : 0
                                    Layout.preferredHeight: 30

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 9
                                        color: mWin.focused ? "#228FB596" : (mWinMa.containsMouse ? "#14E6E2D3" : "transparent")
                                        Behavior on color { ColorAnimation { duration: 130 } }

                                        IconImage {
                                            anchors.centerIn: parent
                                            visible: mWin.ico !== ""
                                            source: mWin.ico
                                            implicitSize: 19
                                            opacity: mWin.focused ? 1.0 : (mWinMa.containsMouse ? 0.95 : 0.62)
                                            mipmap: true
                                            Behavior on opacity { NumberAnimation { duration: 130 } }
                                        }

                                        Rectangle {
                                            anchors.bottom: parent.bottom
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.bottomMargin: 2
                                            width: mWin.focused ? 14 : 0
                                            height: 2
                                            radius: 1
                                            color: "#8fb596"
                                            Behavior on width { NumberAnimation { duration: 170; easing.type: Easing.OutExpo } }
                                        }

                                        MouseArea {
                                            id: mWinMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: if (modelData) mb.focusWindow(modelData.address)
                                        }
                                    }
                                }
                            }
                        }

                        // Inline Media Pill when playing/paused
                        RowLayout {
                            id: mMedia
                            readonly property var pl: mb.activePlayer()
                            readonly property bool active: pl !== null && (pl.trackTitle || "") !== ""
                            visible: active
                            spacing: 8

                            Rectangle {
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: 16
                                color: "#268FB596"
                            }

                            Rectangle {
                                id: mMediaPill
                                Layout.preferredWidth: Math.min(200, mMediaTxt.implicitWidth + 20)
                                Layout.preferredHeight: 26
                                radius: 8
                                color: mMediaMa.containsMouse ? "#208FB596" : "#128FB596"

                                Text {
                                    id: mMediaTxt
                                    anchors.centerIn: parent
                                    width: Math.min(implicitWidth, 180)
                                    text: mMedia.active ? ((mMedia.pl.isPlaying ? "♪ " : "‖ ") + mMedia.pl.trackTitle) : ""
                                    color: (mMedia.pl && mMedia.pl.isPlaying) ? "#e6e2d3" : "#9ea89c"
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }

                                MouseArea {
                                    id: mMediaMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: {
                                        if (!mMedia.active) return;
                                        var p = mMediaPill.mapToItem(null, Math.round(mMediaPill.width / 2), 0);
                                        mb.mediaHoverEnter(matchaWin.modelData, matchaWin.margins.left + Math.round(p.x), matchaWin.margins.top + matchaWin.implicitHeight);
                                    }
                                    onExited: mb.mediaHoverExit()
                                    onClicked: function(ev) {
                                        var pl = mMedia.pl;
                                        if (ev.button === Qt.RightButton) { if (pl) pl.next(); }
                                        else if (ev.button === Qt.MiddleButton) { if (pl) pl.togglePlaying(); }
                                        else mb.toggleMusic();
                                    }
                                }
                            }
                        }
                    }

                    // RIGHT: Volume · Network · Battery · Clock · Theme Mark · Notify
                    RowLayout {
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        spacing: 4

                        // Volume
                        Rectangle {
                            Layout.preferredWidth: mVolRow.implicitWidth + 14
                            Layout.preferredHeight: 26
                            radius: 8
                            color: mVolMa.containsMouse ? "#1A8FB596" : "transparent"

                            Row {
                                id: mVolRow
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: mb.volIcon()
                                    color: mb.volMuted ? "#d67e7e" : "#8fb596"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: !mb.volMuted
                                    text: mb.volPct + "%"
                                    color: "#d4d0c2"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }
                            }

                            MouseArea {
                                id: mVolMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) mb.toggleAudio();
                                    else mb.toggleMute();
                                }
                                onWheel: function(w) {
                                    mb.setVolumeFraction((mb.volPct / 100.0) + (w.angleDelta.y > 0 ? 0.05 : -0.05));
                                }
                            }
                        }

                        // Network
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 26
                            radius: 8
                            color: mNetMa.containsMouse ? "#1A8FB596" : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: mb.netInfo.icon
                                color: mb.netInfo.connected ? "#8fb596" : "#636e64"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: mNetMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) mb.execSh("nm-connection-editor");
                                    else mb.toggleWifi();
                                }
                            }
                        }

                        // Battery
                        Rectangle {
                            readonly property bool crit: !mb.batCharging && mb.batPct >= 0 && mb.batPct <= 12
                            readonly property bool warn: !mb.batCharging && mb.batPct > 12 && mb.batPct <= 25
                            visible: mb.batPct >= 0
                            Layout.preferredWidth: mBatRow.implicitWidth + 14
                            Layout.preferredHeight: 26
                            radius: 8
                            color: crit ? "#d67e7e" : "transparent"

                            Row {
                                id: mBatRow
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: mb.batIcon()
                                    color: parent.parent.crit ? "#111613" : (mb.batCharging ? "#a9ccae" : (parent.parent.warn ? "#d4b47e" : "#9ea89c"))
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: mb.batPct + "%"
                                    color: parent.parent.crit ? "#111613" : (mb.batCharging ? "#a9ccae" : (parent.parent.warn ? "#d4b47e" : "#d4d0c2"))
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }
                            }
                        }

                        // Live Pomodoro Countdown (auto-hides when idle)
                        Rectangle {
                            visible: mb.focusLabel !== ""
                            Layout.preferredWidth: visible ? (mFocRow.implicitWidth + 14) : 0
                            Layout.preferredHeight: 26
                            radius: 8
                            color: mb.focusRunning ? "#8fb596" : "#1A8FB596"

                            Row {
                                id: mFocRow
                                anchors.centerIn: parent
                                spacing: 5
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰔟"
                                    color: mb.focusRunning ? "#111613" : "#a9ccae"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: mb.focusLabel
                                    color: mb.focusRunning ? "#111613" : "#e6e2d3"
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
                                    if (ev.button === Qt.RightButton) mb.toggleFocusRun();
                                    else mb.toggleFocus();
                                }
                            }
                        }

                        // Caffeine Toggle
                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            radius: 8
                            color: mb.caffeineActive ? "#8fb596" : (mCafMa.containsMouse ? "#1A8FB596" : "transparent")
                            Behavior on color { ColorAnimation { duration: 130 } }

                            Text {
                                anchors.centerIn: parent
                                text: mb.caffeineActive ? "󰅶" : "󰛊"
                                color: mb.caffeineActive ? "#111613" : (mCafMa.containsMouse ? "#e6e2d3" : "#707d71")
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: mCafMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mb.toggleCaffeine()
                            }
                        }

                        // System Tray (background apps)
                        TrayStrip {
                            dividerColor: "#228FB596"
                            hoverBg: "#1A8FB596"
                            activeBg: "#2A8FB596"
                            accentColor: "#a9ccae"
                            textColor: "#e6e2d3"
                            pillRadius: 8
                            itemWidth: 24
                            itemHeight: 26
                            onOpenMenu: function(item, ax) { mb.openTrayMenu(item, ax + 12); }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 16
                            color: "#228FB596"
                        }

                        // Clock (HH:MM · Dec 06)
                        Rectangle {
                            Layout.preferredWidth: mClockRow.implicitWidth + 16
                            Layout.preferredHeight: 26
                            radius: 8
                            color: mClockMa.containsMouse ? "#1A8FB596" : "transparent"

                            Row {
                                id: mClockRow
                                anchors.centerIn: parent
                                spacing: 7

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: mb.formatTime()
                                    color: "#e6e2d3"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                    font.bold: true
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: mb.formatShortDate()
                                    color: "#8c968b"
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                }
                            }

                            MouseArea {
                                id: mClockMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mb.toggleClock()
                            }
                        }

                        // Theme Mark 茶
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 26
                            radius: 8
                            color: mThemeMa.containsMouse ? "#8fb596" : "transparent"
                            Behavior on color { ColorAnimation { duration: 140 } }

                            Text {
                                anchors.centerIn: parent
                                text: "茶"
                                color: mThemeMa.containsMouse ? "#111613" : "#8fb596"
                                font.family: "Noto Sans CJK JP"
                                font.pixelSize: 12
                                font.bold: true
                            }

                            MouseArea {
                                id: mThemeMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) mb.toggleTheme();
                                    else mb.openThemePicker();
                                }
                            }
                        }

                        // Notification Bell
                        Rectangle {
                            id: mBell
                            readonly property bool hasUnread: !mb.dndActive && mb.unreadCount > 0
                            Layout.preferredWidth: mBellRow.implicitWidth + 16
                            Layout.preferredHeight: 26
                            radius: 8
                            color: hasUnread ? "#8fb596" : (mBellMa.containsMouse ? "#208FB596" : "#128FB596")
                            Behavior on color { ColorAnimation { duration: 140 } }

                            Row {
                                id: mBellRow
                                anchors.centerIn: parent
                                spacing: 4

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: mb.dndActive ? "󰂛" : (mb.noPopupsActive ? "󰂟" : (mb.unreadCount > 0 ? "󱅫" : "󰂚"))
                                    color: mBell.hasUnread ? "#111613" : (mb.dndActive ? "#636e64" : "#e6e2d3")
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: mBell.hasUnread
                                    text: String(mb.unreadCount)
                                    color: "#111613"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                id: mBellMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) mb.toggleDnd();
                                    else mb.toggleNotifications();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
