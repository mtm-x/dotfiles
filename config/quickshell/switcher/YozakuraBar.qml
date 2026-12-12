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
    id: yz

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

    function normalizeAddr(addr) {
        if (!addr) return "";
        var s = String(addr);
        return s.startsWith("0x") ? s : ("0x" + s);
    }

    function focusWindow(addr) {
        var a = normalizeAddr(addr);
        if (!a) return;
        runProc.running = false;
        runProc.command = ["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({ window = 'address:" + a + "' }))"];
        runProc.running = true;
    }

    function closeWindow(addr) {
        var a = normalizeAddr(addr);
        if (!a) return;
        runProc.running = false;
        runProc.command = ["hyprctl", "eval", "hl.dispatch(hl.dsp.window.close('address:" + a + "'))"];
        runProc.running = true;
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
        onTriggered: yz.now = new Date()
    }

    function pad2(n) { return n < 10 ? "0" + n : String(n); }
    function formatTime() { return pad2(now.getHours()) + ":" + pad2(now.getMinutes()); }
    function formatShortDate() {
        var mos = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        return mos[now.getMonth()] + " " + pad2(now.getDate());
    }

    Process { id: runProc; running: false }

    Variants {
        model: Quickshell.screens

        delegate: Component {
            PanelWindow {
                id: yzWin
                required property var modelData
                screen: modelData

                WlrLayershell.namespace: "quickshell-bar"
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                exclusionMode: ExclusionMode.Auto
                visible: yz.barVisible

                anchors {
                    top: true
                    left: true
                    right: true
                }
                margins {
                    top: 8
                    left: 14
                    right: 14
                    bottom: 0
                }
                implicitHeight: 36
                color: "transparent"

                Rectangle {
                    anchors.fill: parent
                    radius: 18
                    color: "#E20E0B10"
                    border.width: 1
                    border.color: "#2ADFA3B7"

                    // LEFT: Blossom Orb Launcher + Workspace Badge + Open App Icons
                    RowLayout {
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        // Blossom Orb
                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            radius: 13
                            color: yzLaunchMa.containsMouse ? "#dfa3b7" : "#22DFA3B7"
                            border.width: 1
                            border.color: yzLaunchMa.containsMouse ? "#f5eef2" : "#38DFA3B7"
                            Behavior on color { ColorAnimation { duration: 140 } }

                            Text {
                                anchors.centerIn: parent
                                text: "桜"
                                color: yzLaunchMa.containsMouse ? "#0e0b10" : "#dfa3b7"
                                font.family: "Noto Sans CJK JP"
                                font.pixelSize: 12
                                font.bold: true
                            }

                            MouseArea {
                                id: yzLaunchMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) yz.execSh("~/.config/wlogout/logout-simple.sh");
                                    else if (ev.button === Qt.MiddleButton) yz.openThemePicker();
                                    else yz.execSh("qs -c switcher ipc call launcher toggle");
                                }
                            }
                        }

                        // Compact Workspace Capsule (scroll to cycle)
                        Rectangle {
                            Layout.preferredWidth: yzWsTxt.implicitWidth + 14
                            Layout.preferredHeight: 22
                            radius: 11
                            color: "#16DFA3B7"
                            border.width: 1
                            border.color: "#24DFA3B7"

                            Text {
                                id: yzWsTxt
                                anchors.centerIn: parent
                                text: "0" + String(yz.activeWorkspaceId())
                                color: "#dfa3b7"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                                font.bold: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onWheel: function(w) {
                                    var next = yz.activeWorkspaceId() + (w.angleDelta.y > 0 ? -1 : 1);
                                    if (next < 1) next = 5;
                                    if (next > 5) next = 1;
                                    yz.execSh("hyprctl eval 'hl.dispatch(hl.dsp.focus({ workspace = " + next + " }))'");
                                }
                            }
                        }

                        Rectangle {
                            visible: Hyprland.toplevels.values.length > 0
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 14
                            color: "#24DFA3B7"
                        }

                        // Open App Icons with Rose-Petal Underline
                        Repeater {
                            model: Hyprland.toplevels.values

                            delegate: Item {
                                id: yzApp
                                readonly property var ipcObj: modelData ? (modelData.lastIpcObject || {}) : {}
                                readonly property string cls: ipcObj.class || ipcObj.initialClass || ((modelData && modelData.wayland) ? (modelData.wayland.appId || "") : "")
                                readonly property string ico: yz.resolveIcon(cls)
                                readonly property bool focused: modelData ? modelData.activated : false
                                readonly property bool valid: modelData && modelData.workspace && modelData.workspace.id > 0

                                visible: valid
                                Layout.preferredWidth: valid ? 26 : 0
                                Layout.preferredHeight: 26

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 13
                                    color: yzApp.focused ? "#22DFA3B7" : (yzAppMa.containsMouse ? "#14FFFFFF" : "transparent")
                                    Behavior on color { ColorAnimation { duration: 130 } }

                                    IconImage {
                                        anchors.centerIn: parent
                                        visible: yzApp.ico !== ""
                                        source: yzApp.ico
                                        implicitSize: 16
                                        opacity: yzApp.focused ? 1.0 : (yzAppMa.containsMouse ? 0.92 : 0.62)
                                        mipmap: true
                                        Behavior on opacity { NumberAnimation { duration: 130 } }
                                    }

                                    Rectangle {
                                        anchors.bottom: parent.bottom
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottomMargin: 2
                                        width: yzApp.focused ? 10 : 0
                                        height: 2
                                        radius: 1
                                        color: "#dfa3b7"
                                        Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutExpo } }
                                    }

                                    MouseArea {
                                        id: yzAppMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: function(ev) {
                                            if (!modelData) return;
                                            if (ev.button === Qt.MiddleButton) yz.closeWindow(modelData.address);
                                            else yz.focusWindow(modelData.address);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // CENTER: Smoked-Plum Petal Pill (Clock ◇ Date · Live Media)
                    Rectangle {
                        anchors.centerIn: parent
                        height: 26
                        width: yzCenterRow.implicitWidth + 26
                        radius: 13
                        color: yzCenterMa.containsMouse ? "#24DFA3B7" : "#14DFA3B7"
                        border.width: 1
                        border.color: yzCenterMa.containsMouse ? "#66DFA3B7" : "#26DFA3B7"
                        Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutExpo } }
                        Behavior on color { ColorAnimation { duration: 140 } }

                        Row {
                            id: yzCenterRow
                            anchors.centerIn: parent
                            spacing: 8

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: yz.formatTime()
                                color: "#f5eef2"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                                font.bold: true
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "◇"
                                color: "#dfa3b7"
                                font.family: "Inter"
                                font.pixelSize: 9
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: yz.formatShortDate()
                                color: "#a8929f"
                                font.family: "Inter"
                                font.pixelSize: 12
                            }

                            Row {
                                id: yzMediaRow
                                readonly property var pl: yz.activePlayer()
                                visible: pl !== null && (pl.trackTitle || "") !== ""
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 1
                                    height: 11
                                    color: "#36DFA3B7"
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (yzMediaRow.pl && yzMediaRow.pl.isPlaying) ? "♪" : "󰏤"
                                    color: "#dfa3b7"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, 165)
                                    text: yzMediaRow.pl ? (yzMediaRow.pl.trackTitle || "") : ""
                                    color: (yzMediaRow.pl && yzMediaRow.pl.isPlaying) ? "#f5eef2" : "#8e7684"
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        MouseArea {
                            id: yzCenterMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            property bool overMedia: false
                            function syncMediaHover(mx) {
                                var nowOver = yzMediaRow.visible && mx >= (yzCenterRow.x + yzMediaRow.x - 6);
                                if (nowOver && !overMedia) {
                                    overMedia = true;
                                    var p = yzMediaRow.mapToItem(null, Math.round(yzMediaRow.width / 2), 0);
                                    yz.mediaHoverEnter(yzWin.modelData, yzWin.margins.left + Math.round(p.x), yzWin.margins.top + yzWin.implicitHeight);
                                } else if (!nowOver && overMedia) {
                                    overMedia = false;
                                    yz.mediaHoverExit();
                                }
                            }
                            onEntered: syncMediaHover(mouseX)
                            onPositionChanged: function(ev) { syncMediaHover(ev.x); }
                            onExited: {
                                if (overMedia) {
                                    overMedia = false;
                                    yz.mediaHoverExit();
                                }
                            }
                            onClicked: function(ev) {
                                var pl = yz.activePlayer();
                                if (pl && (pl.trackTitle || "") !== "") {
                                    if (ev.button === Qt.RightButton) pl.next();
                                    else if (ev.button === Qt.MiddleButton) pl.togglePlaying();
                                    else yz.toggleMusic();
                                } else {
                                    yz.toggleClock();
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
                            Layout.preferredWidth: yzVolRow.implicitWidth + 14
                            Layout.preferredHeight: 24
                            radius: 12
                            color: yzVolMa.containsMouse ? "#1FDFA3B7" : "transparent"

                            Row {
                                id: yzVolRow
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: yz.volIcon()
                                    color: yz.volMuted ? "#d97a8c" : "#dfa3b7"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: yz.volMuted ? "MUTE" : (yz.volPct + "%")
                                    color: yz.volMuted ? "#8e7684" : "#f5eef2"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }
                            }

                            MouseArea {
                                id: yzVolMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) yz.toggleAudio();
                                    else yz.toggleMute();
                                }
                                onWheel: function(w) {
                                    yz.setVolumeFraction((yz.volPct / 100.0) + (w.angleDelta.y > 0 ? 0.05 : -0.05));
                                }
                            }
                        }

                        // Network
                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 24
                            radius: 12
                            color: yzNetMa.containsMouse ? "#1FDFA3B7" : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: yz.netInfo.icon
                                color: yz.netInfo.connected ? "#dfa3b7" : "#6e5c67"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: yzNetMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) yz.execSh("nm-connection-editor");
                                    else yz.toggleWifi();
                                }
                            }
                        }

                        // Battery
                        Rectangle {
                            readonly property bool crit: !yz.batCharging && yz.batPct >= 0 && yz.batPct <= 12
                            readonly property bool warn: !yz.batCharging && yz.batPct > 12 && yz.batPct <= 25
                            visible: yz.batPct >= 0
                            Layout.preferredWidth: yzBatRow.implicitWidth + 12
                            Layout.preferredHeight: 24
                            radius: 12
                            color: crit ? "#d97a8c" : "transparent"

                            Row {
                                id: yzBatRow
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: yz.batIcon()
                                    color: parent.parent.crit ? "#0e0b10" : (yz.batCharging ? "#95bfa4" : (parent.parent.warn ? "#e3c296" : "#cfb9c6"))
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: yz.batPct + "%"
                                    color: parent.parent.crit ? "#0e0b10" : (yz.batCharging ? "#95bfa4" : (parent.parent.warn ? "#e3c296" : "#f5eef2"))
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }
                            }
                        }

                        // Live Pomodoro Countdown (auto-hides when idle)
                        Rectangle {
                            visible: yz.focusLabel !== ""
                            Layout.preferredWidth: visible ? (yzFocRow.implicitWidth + 16) : 0
                            Layout.preferredHeight: 24
                            radius: 12
                            color: yz.focusRunning ? "#dfa3b7" : "#1FDFA3B7"

                            Row {
                                id: yzFocRow
                                anchors.centerIn: parent
                                spacing: 5
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰔟"
                                    color: yz.focusRunning ? "#0e0b10" : "#dfa3b7"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: yz.focusLabel
                                    color: yz.focusRunning ? "#0e0b10" : "#f5eef2"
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
                                    if (ev.button === Qt.RightButton) yz.toggleFocusRun();
                                    else yz.toggleFocus();
                                }
                            }
                        }

                        // Caffeine Toggle
                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 24
                            radius: 12
                            color: yz.caffeineActive ? "#dfa3b7" : (yzCafMa.containsMouse ? "#1FDFA3B7" : "transparent")
                            Behavior on color { ColorAnimation { duration: 130 } }

                            Text {
                                anchors.centerIn: parent
                                text: yz.caffeineActive ? "󰅶" : "󰛊"
                                color: yz.caffeineActive ? "#0e0b10" : (yzCafMa.containsMouse ? "#f5eef2" : "#856e7b")
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: yzCafMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: yz.toggleCaffeine()
                            }
                        }

                        // System Tray (background apps)
                        TrayStrip {
                            dividerColor: "#26DFA3B7"
                            hoverBg: "#1FDFA3B7"
                            activeBg: "#2EDFA3B7"
                            accentColor: "#f5eef2"
                            textColor: "#f5eef2"
                            pillRadius: 12
                            itemWidth: 24
                            itemHeight: 24
                            onOpenMenu: function(item, ax) { yz.openTrayMenu(item, ax + 14); }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 14
                            color: "#26DFA3B7"
                        }

                        // Theme Mark 桜
                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 24
                            radius: 12
                            color: yzThemeMa.containsMouse ? "#dfa3b7" : "transparent"
                            Behavior on color { ColorAnimation { duration: 140 } }

                            Text {
                                anchors.centerIn: parent
                                text: "桜"
                                color: yzThemeMa.containsMouse ? "#0e0b10" : "#dfa3b7"
                                font.family: "Noto Sans CJK JP"
                                font.pixelSize: 12
                                font.bold: true
                            }

                            MouseArea {
                                id: yzThemeMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) yz.toggleTheme();
                                    else yz.openThemePicker();
                                }
                            }
                        }

                        // Notification Bell
                        Rectangle {
                            id: yzBell
                            readonly property bool hasUnread: !yz.dndActive && yz.unreadCount > 0
                            Layout.preferredWidth: yzBellRow.implicitWidth + 16
                            Layout.preferredHeight: 24
                            radius: 12
                            color: hasUnread ? "#dfa3b7" : (yzBellMa.containsMouse ? "#24DFA3B7" : "#14DFA3B7")
                            Behavior on color { ColorAnimation { duration: 140 } }

                            Row {
                                id: yzBellRow
                                anchors.centerIn: parent
                                spacing: 4

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: yz.dndActive ? "󰂛" : (yz.noPopupsActive ? "󰂟" : (yz.unreadCount > 0 ? "󱅫" : "󰂚"))
                                    color: yzBell.hasUnread ? "#0e0b10" : (yz.dndActive ? "#6e5c67" : "#f5eef2")
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: yzBell.hasUnread
                                    text: String(yz.unreadCount)
                                    color: "#0e0b10"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                id: yzBellMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) yz.toggleDnd();
                                    else yz.toggleNotifications();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
