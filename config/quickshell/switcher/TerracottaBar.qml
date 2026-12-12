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
    id: tc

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
            var ic = pct >= 75 ? "󰤨" : (pct >= 50 ? "󰤥" : (pct >= 25 ? "󰤢" : "󰤟"));
            return { icon: ic, connected: true };
        }
        return { icon: "󰤭", connected: false };
    }

    function activePlayer() {
        var list = Mpris.players ? Mpris.players.values : [];
        var fallback = null;
        for (var i = 0; i < list.length; i++) {
            var p = list[i];
            if (!p) continue;
            if (p.isPlaying) return p;
            if (!fallback && (p.trackTitle || "") !== "") fallback = p;
        }
        return fallback;
    }

    function activeWindowInfo() {
        var wins = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        for (var i = 0; i < wins.length; i++) {
            var w = wins[i];
            if (w && w.activated && w.workspace && w.workspace.id > 0) {
                var obj = w.lastIpcObject || {};
                var cls = obj.class || obj.initialClass || (w.wayland ? (w.wayland.appId || "") : "");
                var title = obj.title || cls || "";
                return { cls: cls, title: title, icon: resolveIcon(cls) };
            }
        }
        return null;
    }

    function romanNum(n) {
        var map = ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"];
        return (n >= 1 && n < map.length) ? map[n] : String(n);
    }

    function workspaceHasWindows(wsId) {
        var wins = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        for (var i = 0; i < wins.length; i++) {
            if (wins[i] && wins[i].workspace && wins[i].workspace.id === wsId) return true;
        }
        return false;
    }

    function activeWorkspaceId() {
        return (Hyprland.focusedWorkspace) ? Hyprland.focusedWorkspace.id : 1;
    }

    function volIcon() {
        if (volMuted || volPct === 0) return "󰖁";
        if (volPct < 35) return "󰕿";
        if (volPct < 70) return "󰖀";
        return "󰕾";
    }

    function batIcon() {
        if (batPlugged) return "󰚥";
        if (batCharging) return "󰂄";
        if (batPct >= 90) return "󰁹";
        if (batPct >= 75) return "󰂀";
        if (batPct >= 55) return "󰁾";
        if (batPct >= 35) return "󰁼";
        if (batPct >= 15) return "󰁺";
        return "󰂃";
    }

    function toggleBar() { barVisible = !barVisible; }

    function toggleMute() {
        if (sink && sink.audio) sink.audio.muted = !sink.audio.muted;
    }

    function setVolumeFraction(frac) {
        if (sink && sink.audio) {
            var clamped = Math.max(0.0, Math.min(1.5, frac));
            sink.audio.volume = clamped;
            if (sink.audio.muted && clamped > 0) sink.audio.muted = false;
        }
    }

    function execSh(cmd) {
        runProc.command = ["sh", "-c", cmd];
        runProc.running = true;
    }

    function switchWorkspace(wsId) {
        execSh("hyprctl eval 'hl.dispatch(hl.dsp.focus({ workspace = " + wsId + " }))'");
    }

    function resolveIcon(cls) {
        var raw = (cls || "").trim();
        if (!raw) return "";
        // Custom kitty classes (session-manager kitty-ws-N, scratchpads) -> kitty icon
        raw = /^(kitty-ws-.+|kitty-session.*|floating-kitty|cliamp-scratchpad|bluetui-window|nmtui-window|tty-clock-window)$/i.test(raw) ? "kitty" : raw;
        var low = raw.toLowerCase();
        var map = {
            "kitty": "kitty",
            "floating-kitty": "kitty",
            "cliamp-scratchpad": "multimedia-player",
            "zen": "zen-browser",
            "zen-browser": "zen-browser",
            "firefox": "firefox",
            "discord": "discord",
            "vesktop": "vesktop",
            "code": "visual-studio-code",
            "code-oss": "visual-studio-code",
            "antigravity": "antigravity",
            "thunar": "org.xfce.thunar",
            "org.kde.dolphin": "org.kde.dolphin",
            "sioyek": "sioyek",
            "spotify": "spotify",
            "steam": "steam",
            "obsidian": "obsidian",
            "gimp": "gimp",
            "blender": "blender",
            "vlc": "vlc",
            "mpv": "mpv",
            "com.obsproject.studio": "com.obsproject.Studio"
        };
        var candidates = [];
        if (map[low]) candidates.push(map[low]);
        candidates.push(low, raw);
        var entry = DesktopEntries.heuristicLookup(raw);
        if (entry && entry.icon) candidates.push(entry.icon);
        for (var i = 0; i < candidates.length; i++) {
            var p = Quickshell.iconPath(candidates[i], true);
            if (p && p !== "") return p;
        }
        return "";
    }

    property date now: new Date()
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: tc.now = new Date()
    }

    function pad2(n) { return n < 10 ? "0" + n : String(n); }
    function formatTime() { return pad2(now.getHours()) + ":" + pad2(now.getMinutes()); }
    function formatShortDate() {
        var days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
        var mos = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        return days[now.getDay()] + " " + pad2(now.getDate()) + " " + mos[now.getMonth()];
    }

    Process { id: runProc; running: false }

    Variants {
        model: Quickshell.screens

        delegate: Component {
            PanelWindow {
                id: tcWin
                required property var modelData
                screen: modelData

                WlrLayershell.namespace: "quickshell-bar"
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                exclusionMode: ExclusionMode.Auto
                visible: tc.barVisible

                anchors {
                    top: true
                    left: true
                    right: true
                }
                margins {
                    top: 8
                    left: 12
                    right: 12
                    bottom: 0
                }
                implicitHeight: 36
                color: "transparent"

                Rectangle {
                    anchors.fill: parent
                    radius: 10
                    color: "#E4140F0C"
                    border.width: 1
                    border.color: "#2AD97757"

                    // Warm terracotta-to-ochre top hairline shimmer
                    Rectangle {
                        anchors.top: parent.top
                        anchors.topMargin: 1
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(parent.width - 40, 260)
                        height: 1
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 0.3; color: "#88d97757" }
                            GradientStop { position: 0.5; color: "#cce8b88a" }
                            GradientStop { position: 0.7; color: "#88d97757" }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }

                    // LEFT: Kiln Launcher + Roman Numeral Workspaces + Active Window
                    RowLayout {
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        // Launcher Kiln Seal
                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 24
                            radius: 6
                            color: tcLaunchMa.containsMouse ? "#d97757" : "#22D97757"
                            border.width: 1
                            border.color: tcLaunchMa.containsMouse ? "#e8b88a" : "#33D97757"
                            Behavior on color { ColorAnimation { duration: 140 } }

                            Text {
                                anchors.centerIn: parent
                                text: "陶"
                                color: tcLaunchMa.containsMouse ? "#140f0c" : "#e8b88a"
                                font.family: "Noto Sans CJK JP"
                                font.pixelSize: 12
                                font.bold: true
                            }

                            MouseArea {
                                id: tcLaunchMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) tc.execSh("~/.config/wlogout/logout-simple.sh");
                                    else if (ev.button === Qt.MiddleButton) tc.openThemePicker();
                                    else tc.execSh("qs -c switcher ipc call launcher toggle");
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 14
                            color: "#26D97757"
                        }

                        // Roman Numeral Workspaces (I .. V+)
                        Row {
                            spacing: 3
                            Layout.alignment: Qt.AlignVCenter

                            Repeater {
                                model: [1, 2, 3, 4, 5, 6, 7]

                                delegate: Rectangle {
                                    id: tcWsBtn
                                    readonly property int wsId: modelData
                                    readonly property bool active: tc.activeWorkspaceId() === wsId
                                    readonly property bool occupied: tc.workspaceHasWindows(wsId)
                                    visible: wsId <= 5 || active || occupied
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: visible ? (active ? 28 : 22) : 0
                                    height: 22
                                    radius: 6
                                    color: active ? "#d97757" : (tcWsMa.containsMouse ? "#24D97757" : (occupied ? "#14E8B88A" : "transparent"))
                                    Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutExpo } }
                                    Behavior on color { ColorAnimation { duration: 130 } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: tc.romanNum(tcWsBtn.wsId)
                                        color: tcWsBtn.active ? "#140f0c" : (tcWsBtn.occupied ? "#e8b88a" : "#756558")
                                        font.family: "Inter"
                                        font.pixelSize: 10
                                        font.bold: tcWsBtn.active || tcWsBtn.occupied
                                    }

                                    MouseArea {
                                        id: tcWsMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: tc.switchWorkspace(tcWsBtn.wsId)
                                    }
                                }
                            }
                        }

                        // Active Window Pill
                        Row {
                            id: tcWinInfo
                            readonly property var info: tc.activeWindowInfo()
                            visible: info !== null && info.title !== ""
                            spacing: 6
                            Layout.leftMargin: 4
                            Layout.alignment: Qt.AlignVCenter

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 1
                                height: 12
                                color: "#26D97757"
                            }

                            IconImage {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: tcWinInfo.info && tcWinInfo.info.icon !== ""
                                source: tcWinInfo.info ? tcWinInfo.info.icon : ""
                                implicitSize: 15
                                mipmap: true
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, 180)
                                text: tcWinInfo.info ? tcWinInfo.info.title : ""
                                color: "#d6c8ba"
                                font.family: "Inter"
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // CENTER: Ochre-Bordered Clock · Date · Live Media Pill
                    Rectangle {
                        anchors.centerIn: parent
                        height: 26
                        width: tcCenterRow.implicitWidth + 24
                        radius: 8
                        color: tcCenterMa.containsMouse ? "#20D97757" : "#12E8B88A"
                        border.width: 1
                        border.color: tcCenterMa.containsMouse ? "#66E8B88A" : "#26D97757"
                        Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutExpo } }
                        Behavior on color { ColorAnimation { duration: 140 } }

                        Row {
                            id: tcCenterRow
                            anchors.centerIn: parent
                            spacing: 8

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: tc.formatTime()
                                color: "#f2e9df"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                                font.bold: true
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "·"
                                color: "#d97757"
                                font.family: "Inter"
                                font.pixelSize: 13
                                font.bold: true
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: tc.formatShortDate()
                                color: "#a89685"
                                font.family: "Inter"
                                font.pixelSize: 12
                            }

                            Row {
                                id: tcMediaRow
                                readonly property var pl: tc.activePlayer()
                                visible: pl !== null && (pl.trackTitle || "") !== ""
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 1
                                    height: 11
                                    color: "#38D97757"
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (tcMediaRow.pl && tcMediaRow.pl.isPlaying) ? "󰎈" : "󰏤"
                                    color: "#e8b88a"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, 165)
                                    text: tcMediaRow.pl ? (tcMediaRow.pl.trackTitle || "") : ""
                                    color: (tcMediaRow.pl && tcMediaRow.pl.isPlaying) ? "#f2e9df" : "#8f7e70"
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        MouseArea {
                            id: tcCenterMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            property bool overMedia: false
                            function syncMediaHover(mx) {
                                var nowOver = tcMediaRow.visible && mx >= (tcCenterRow.x + tcMediaRow.x - 6);
                                if (nowOver && !overMedia) {
                                    overMedia = true;
                                    var p = tcMediaRow.mapToItem(null, Math.round(tcMediaRow.width / 2), 0);
                                    tc.mediaHoverEnter(tcWin.modelData, tcWin.margins.left + Math.round(p.x), tcWin.margins.top + tcWin.implicitHeight);
                                } else if (!nowOver && overMedia) {
                                    overMedia = false;
                                    tc.mediaHoverExit();
                                }
                            }
                            onEntered: syncMediaHover(mouseX)
                            onPositionChanged: function(ev) { syncMediaHover(ev.x); }
                            onExited: {
                                if (overMedia) {
                                    overMedia = false;
                                    tc.mediaHoverExit();
                                }
                            }
                            onClicked: function(ev) {
                                var pl = tc.activePlayer();
                                if (pl && (pl.trackTitle || "") !== "") {
                                    if (ev.button === Qt.RightButton) pl.next();
                                    else if (ev.button === Qt.MiddleButton) pl.togglePlaying();
                                    else tc.toggleMusic();
                                } else {
                                    tc.toggleClock();
                                }
                            }
                        }
                    }

                    // RIGHT: Volume · Network · Battery · System Tray · Theme Mark · Bell
                    RowLayout {
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        // Volume
                        Rectangle {
                            Layout.preferredWidth: tcVolRow.implicitWidth + 14
                            Layout.preferredHeight: 24
                            radius: 7
                            color: tcVolMa.containsMouse ? "#1ED97757" : "transparent"

                            Row {
                                id: tcVolRow
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tc.volIcon()
                                    color: tc.volMuted ? "#d96b57" : "#e8b88a"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tc.volMuted ? "MUTE" : (tc.volPct + "%")
                                    color: tc.volMuted ? "#8f7e70" : "#f2e9df"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }
                            }

                            MouseArea {
                                id: tcVolMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) tc.toggleAudio();
                                    else tc.toggleMute();
                                }
                                onWheel: function(w) {
                                    tc.setVolumeFraction((tc.volPct / 100.0) + (w.angleDelta.y > 0 ? 0.05 : -0.05));
                                }
                            }
                        }

                        // Network
                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 24
                            radius: 7
                            color: tcNetMa.containsMouse ? "#1ED97757" : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: tc.netInfo.icon
                                color: tc.netInfo.connected ? "#d97757" : "#6e5f53"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: tcNetMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) tc.execSh("nm-connection-editor");
                                    else tc.toggleWifi();
                                }
                            }
                        }

                        // Battery
                        Rectangle {
                            readonly property bool crit: !tc.batCharging && tc.batPct >= 0 && tc.batPct <= 12
                            readonly property bool warn: !tc.batCharging && tc.batPct > 12 && tc.batPct <= 25
                            visible: tc.batPct >= 0
                            Layout.preferredWidth: tcBatRow.implicitWidth + 12
                            Layout.preferredHeight: 24
                            radius: 7
                            color: crit ? "#d96b57" : "transparent"

                            Row {
                                id: tcBatRow
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tc.batIcon()
                                    color: parent.parent.crit ? "#140f0c" : (tc.batCharging ? "#9db07d" : (parent.parent.warn ? "#e8b88a" : "#cbbcab"))
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tc.batPct + "%"
                                    color: parent.parent.crit ? "#140f0c" : (tc.batCharging ? "#9db07d" : (parent.parent.warn ? "#e8b88a" : "#f2e9df"))
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }
                            }
                        }

                        // Live Pomodoro Countdown (auto-hides when idle)
                        Rectangle {
                            visible: tc.focusLabel !== ""
                            Layout.preferredWidth: visible ? (tcFocRow.implicitWidth + 14) : 0
                            Layout.preferredHeight: 24
                            radius: 7
                            color: tc.focusRunning ? "#d97757" : "#1ED97757"

                            Row {
                                id: tcFocRow
                                anchors.centerIn: parent
                                spacing: 5
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰔟"
                                    color: tc.focusRunning ? "#140f0c" : "#e8b88a"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tc.focusLabel
                                    color: tc.focusRunning ? "#140f0c" : "#f2e9df"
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
                                    if (ev.button === Qt.RightButton) tc.toggleFocusRun();
                                    else tc.toggleFocus();
                                }
                            }
                        }

                        // Caffeine Toggle
                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 24
                            radius: 7
                            color: tc.caffeineActive ? "#d97757" : (tcCafMa.containsMouse ? "#1ED97757" : "transparent")
                            Behavior on color { ColorAnimation { duration: 130 } }

                            Text {
                                anchors.centerIn: parent
                                text: tc.caffeineActive ? "󰅶" : "󰛊"
                                color: tc.caffeineActive ? "#140f0c" : (tcCafMa.containsMouse ? "#f2e9df" : "#827163")
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: tcCafMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: tc.toggleCaffeine()
                            }
                        }

                        // System Tray (background apps)
                        TrayStrip {
                            dividerColor: "#26D97757"
                            hoverBg: "#1ED97757"
                            activeBg: "#2ED97757"
                            accentColor: "#e8b88a"
                            textColor: "#f2e9df"
                            pillRadius: 7
                            itemWidth: 24
                            itemHeight: 24
                            onOpenMenu: function(item, ax) { tc.openTrayMenu(item, ax + 12); }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 14
                            color: "#26D97757"
                        }

                        // Theme Mark 陶
                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 24
                            radius: 7
                            color: tcThemeMa.containsMouse ? "#d97757" : "transparent"
                            Behavior on color { ColorAnimation { duration: 140 } }

                            Text {
                                anchors.centerIn: parent
                                text: "陶"
                                color: tcThemeMa.containsMouse ? "#140f0c" : "#d97757"
                                font.family: "Noto Sans CJK JP"
                                font.pixelSize: 12
                                font.bold: true
                            }

                            MouseArea {
                                id: tcThemeMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) tc.toggleTheme();
                                    else tc.openThemePicker();
                                }
                            }
                        }

                        // Notification Bell
                        Rectangle {
                            id: tcBell
                            readonly property bool hasUnread: !tc.dndActive && tc.unreadCount > 0
                            Layout.preferredWidth: tcBellRow.implicitWidth + 16
                            Layout.preferredHeight: 24
                            radius: 7
                            color: hasUnread ? "#d97757" : (tcBellMa.containsMouse ? "#24D97757" : "#14D97757")
                            Behavior on color { ColorAnimation { duration: 140 } }

                            Row {
                                id: tcBellRow
                                anchors.centerIn: parent
                                spacing: 4

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tc.dndActive ? "󰂛" : (tc.noPopupsActive ? "󰂟" : (tc.unreadCount > 0 ? "󱅫" : "󰂚"))
                                    color: tcBell.hasUnread ? "#140f0c" : (tc.dndActive ? "#6e5f53" : "#f2e9df")
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: tcBell.hasUnread
                                    text: String(tc.unreadCount)
                                    color: "#140f0c"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                id: tcBellMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) tc.toggleDnd();
                                    else tc.toggleNotifications();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
