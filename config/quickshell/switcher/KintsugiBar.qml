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
    id: kb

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
                return { icon: "󰈀", label: "ETH", connected: true };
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
            return { icon: ic, label: "NET", connected: true };
        }
        return { icon: "󰤭", label: "OFF", connected: false };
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
        runProc.running = false;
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
        onTriggered: kb.now = new Date()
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
                id: kbWin
                required property var modelData
                screen: modelData

                WlrLayershell.namespace: "quickshell-bar"
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                exclusionMode: ExclusionMode.Auto
                visible: kb.barVisible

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

                // ── LEFT ISLAND: Velvet Orb · Pill Workspaces · Active Window ──
                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    height: 36
                    width: leftRow.implicitWidth + 14
                    radius: 14
                    color: "#EA0B0B0F"
                    border.width: 1
                    border.color: "#249A8EC2"

                    RowLayout {
                        id: leftRow
                        anchors.centerIn: parent
                        spacing: 6

                        // 紫 Velvet Launcher Orb
                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            radius: 10
                            color: kbLaunchMa.containsMouse ? "#9a8ec2" : "#1C9A8EC2"
                            border.width: 1
                            border.color: kbLaunchMa.containsMouse ? "#c0b8d8" : "#349A8EC2"
                            Behavior on color { ColorAnimation { duration: 120 } }

                            Text {
                                anchors.centerIn: parent
                                text: "紫"
                                color: kbLaunchMa.containsMouse ? "#0b0b0f" : "#c0b8d8"
                                font.family: "Noto Sans CJK JP"
                                font.pixelSize: 12
                                font.weight: Font.Bold
                            }

                            MouseArea {
                                id: kbLaunchMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) kb.execSh("~/.config/wlogout/logout-simple.sh");
                                    else if (ev.button === Qt.MiddleButton) kb.openThemePicker();
                                    else kb.execSh("qs -c switcher ipc call launcher toggle");
                                }
                            }
                        }

                        // Soft Pill Workspaces
                        Row {
                            spacing: 4
                            Repeater {
                                model: [1, 2, 3, 4, 5, 6, 7]

                                delegate: Rectangle {
                                    id: kbWsCell
                                    readonly property int wsId: modelData
                                    readonly property bool active: kb.activeWorkspaceId() === wsId
                                    readonly property bool occupied: kb.workspaceHasWindows(wsId)
                                    visible: wsId <= 5 || active || occupied
                                    width: visible ? (active ? 28 : 22) : 0
                                    height: 22
                                    radius: 8
                                    color: active ? "#9a8ec2" : (kbWsMa.containsMouse ? "#1E9A8EC2" : (occupied ? "#149A8EC2" : "transparent"))
                                    Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: String(kbWsCell.wsId)
                                        color: kbWsCell.active ? "#0b0b0f" : (kbWsCell.occupied ? "#c8c2dc" : "#646173")
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 11
                                        font.weight: kbWsCell.active ? Font.Bold : Font.Medium
                                    }

                                    MouseArea {
                                        id: kbWsMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: kb.switchWorkspace(kbWsCell.wsId)
                                    }
                                }
                            }
                        }

                        // Active Window Chip
                        Item {
                            id: kbWinCell
                            readonly property var info: kb.activeWindowInfo()
                            visible: info !== null && info.title !== ""
                            Layout.preferredWidth: visible ? (kbWinRow.implicitWidth + 14) : 0
                            Layout.preferredHeight: 26

                            Rectangle {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: 1; height: 14
                                color: "#229A8EC2"
                            }

                            Row {
                                id: kbWinRow
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                spacing: 7

                                IconImage {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: kbWinCell.info && kbWinCell.info.icon !== ""
                                    source: kbWinCell.info ? kbWinCell.info.icon : ""
                                    implicitSize: 14
                                    mipmap: true
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, 190)
                                    text: kbWinCell.info ? kbWinCell.info.title : ""
                                    color: "#c5c1d2"
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }

                // ── CENTER ISLAND: Sculpted Clock + Quiet Media Pill ──
                Rectangle {
                    id: centerIsland
                    readonly property var pl: kb.activePlayer()
                    readonly property bool hasMedia: pl !== null && (pl.trackTitle || "") !== ""
                    anchors.centerIn: parent
                    height: 36
                    width: centerRow.implicitWidth + 28
                    radius: 14
                    color: "#EA0B0B0F"
                    border.width: 1
                    border.color: "#249A8EC2"

                    RowLayout {
                        id: centerRow
                        anchors.centerIn: parent
                        height: 36
                        spacing: 10

                        // Clock button (clean Item wrapper so implicitWidth/height never collapse)
                        Item {
                            Layout.preferredWidth: clockInner.implicitWidth
                            Layout.preferredHeight: 36

                            Row {
                                id: clockInner
                                anchors.centerIn: parent
                                spacing: 7

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.formatTime()
                                    color: "#ebe9f2"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.formatShortDate()
                                    color: "#9a8ec2"
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: kb.toggleClock()
                            }
                        }

                        // Media divider + title (auto-hides when silent)
                        Rectangle {
                            visible: centerIsland.hasMedia
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 14
                            color: "#249A8EC2"
                        }

                        Item {
                            id: kbMediaBox
                            visible: centerIsland.hasMedia
                            Layout.preferredWidth: mediaInner.implicitWidth
                            Layout.preferredHeight: 36

                            Row {
                                id: mediaInner
                                anchors.centerIn: parent
                                spacing: 6

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (centerIsland.pl && centerIsland.pl.isPlaying) ? "♪" : "󰏤"
                                    color: "#9a8ec2"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, 180)
                                    text: centerIsland.pl ? (centerIsland.pl.trackTitle || "") : ""
                                    color: (centerIsland.pl && centerIsland.pl.isPlaying) ? "#ebe9f2" : "#7b788a"
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                onEntered: {
                                    if (!centerIsland.hasMedia) return;
                                    var p = kbMediaBox.mapToItem(null, Math.round(kbMediaBox.width / 2), 0);
                                    kb.mediaHoverEnter(kbWin.modelData, kbWin.margins.left + Math.round(p.x), kbWin.margins.top + kbWin.implicitHeight);
                                }
                                onExited: kb.mediaHoverExit()
                                onClicked: function(ev) {
                                    var pl = kb.activePlayer();
                                    if (!pl) return;
                                    if (ev.button === Qt.RightButton) pl.next();
                                    else if (ev.button === Qt.MiddleButton) pl.togglePlaying();
                                    else kb.toggleMusic();
                                }
                            }
                        }
                    }
                }

                // ── RIGHT ISLAND: Audio · Net · Bat · Focus · Caffeine · Tray · Bell ──
                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: 36
                    width: rightRow.implicitWidth + 14
                    radius: 14
                    color: "#EA0B0B0F"
                    border.width: 1
                    border.color: "#249A8EC2"

                    RowLayout {
                        id: rightRow
                        anchors.centerIn: parent
                        spacing: 4

                        // Audio
                        Rectangle {
                            Layout.preferredWidth: kbVolRow.implicitWidth + 14
                            Layout.preferredHeight: 26
                            radius: 9
                            color: kbVolMa.containsMouse ? "#1E9A8EC2" : "transparent"

                            Row {
                                id: kbVolRow
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.volIcon()
                                    color: kb.volMuted ? "#d9778b" : "#9a8ec2"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.volMuted ? "MUTE" : (kb.volPct + "%")
                                    color: kb.volMuted ? "#7b788a" : "#dcd8e8"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                }
                            }

                            MouseArea {
                                id: kbVolMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) kb.toggleAudio();
                                    else kb.toggleMute();
                                }
                                onWheel: function(w) {
                                    kb.setVolumeFraction((kb.volPct / 100.0) + (w.angleDelta.y > 0 ? 0.05 : -0.05));
                                }
                            }
                        }

                        // Network
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 26
                            radius: 9
                            color: kbNetMa.containsMouse ? "#1E9A8EC2" : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: kb.netInfo.icon
                                color: kb.netInfo.connected ? "#9a8ec2" : "#646173"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: kbNetMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) kb.execSh("nm-connection-editor");
                                    else kb.toggleWifi();
                                }
                            }
                        }

                        // Battery
                        Rectangle {
                            readonly property bool crit: !kb.batCharging && kb.batPct >= 0 && kb.batPct <= 12
                            readonly property bool warn: !kb.batCharging && kb.batPct > 12 && kb.batPct <= 25
                            visible: kb.batPct >= 0
                            Layout.preferredWidth: kbBatRow.implicitWidth + 14
                            Layout.preferredHeight: 26
                            radius: 9
                            color: crit ? "#38D9778B" : "transparent"

                            Row {
                                id: kbBatRow
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.batIcon()
                                    color: parent.parent.crit ? "#d9778b" : (kb.batCharging ? "#86c5a3" : (parent.parent.warn ? "#d9b87a" : "#9a8ec2"))
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.batPct + "%"
                                    color: parent.parent.crit ? "#ebe9f2" : (kb.batCharging ? "#86c5a3" : "#dcd8e8")
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                }
                            }
                        }

                        // Focus Pomodoro pill
                        Rectangle {
                            visible: kb.focusLabel !== ""
                            Layout.preferredWidth: visible ? (kbFocRow.implicitWidth + 14) : 0
                            Layout.preferredHeight: 26
                            radius: 9
                            color: kb.focusRunning ? "#229A8EC2" : (kbFocMa.containsMouse ? "#169A8EC2" : "transparent")
                            border.width: kb.focusRunning ? 1 : 0
                            border.color: "#449A8EC2"

                            Row {
                                id: kbFocRow
                                anchors.centerIn: parent
                                spacing: 5
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰔟"
                                    color: kb.focusRunning ? "#c0b8d8" : "#7b788a"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.focusLabel
                                    color: "#ebe9f2"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                    font.weight: kb.focusRunning ? Font.DemiBold : Font.Normal
                                }
                            }

                            MouseArea {
                                id: kbFocMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) kb.toggleFocusRun();
                                    else kb.toggleFocus();
                                }
                            }
                        }

                        // Caffeine toggle
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 26
                            radius: 9
                            color: kb.caffeineActive ? "#229A8EC2" : (kbCafMa.containsMouse ? "#169A8EC2" : "transparent")
                            Behavior on color { ColorAnimation { duration: 120 } }

                            Text {
                                anchors.centerIn: parent
                                text: kb.caffeineActive ? "󰅶" : "󰛊"
                                color: kb.caffeineActive ? "#c0b8d8" : (kbCafMa.containsMouse ? "#ebe9f2" : "#726f82")
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: kbCafMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: kb.toggleCaffeine()
                            }
                        }

                        // System Tray
                        TrayStrip {
                            fullHeightDivider: false
                            dividerColor: "#209A8EC2"
                            hoverBg: "#1E9A8EC2"
                            activeBg: "#2E9A8EC2"
                            accentColor: "#9a8ec2"
                            textColor: "#ebe9f2"
                            pillRadius: 8
                            itemWidth: 24
                            itemHeight: 24
                            horizontalPadding: 4
                            onOpenMenu: function(item, ax) { kb.openTrayMenu(item, ax); }
                        }

                        // Notification Bell
                        Rectangle {
                            id: kbBell
                            readonly property bool hasUnread: !kb.dndActive && kb.unreadCount > 0
                            Layout.preferredWidth: kbBellRow.implicitWidth + 14
                            Layout.preferredHeight: 26
                            radius: 9
                            color: kbBell.hasUnread ? "#9a8ec2" : (kbBellMa.containsMouse ? "#1E9A8EC2" : "transparent")
                            Behavior on color { ColorAnimation { duration: 120 } }

                            Row {
                                id: kbBellRow
                                anchors.centerIn: parent
                                spacing: 4

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.dndActive ? "󰂛" : (kb.noPopupsActive ? "󰂟" : (kb.unreadCount > 0 ? "󱅫" : "󰂚"))
                                    color: kbBell.hasUnread ? "#0b0b0f" : (kb.dndActive ? "#646173" : "#c0b8d8")
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: kbBell.hasUnread
                                    text: String(kb.unreadCount)
                                    color: "#0b0b0f"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                }
                            }

                            MouseArea {
                                id: kbBellMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(ev) {
                                    if (ev.button === Qt.RightButton) kb.toggleDnd();
                                    else kb.toggleNotifications();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
