import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Layouts

Item {
    id: tb

    // Wired directly to ShellRoot & NotifyCenter (0 extra IPC / 0 polling)
    property string themeId: "sumi-ink"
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

    readonly property bool isSumi: themeId === "sumi-ink"
    readonly property bool isMonolith: themeId === "monolith"
    readonly property bool isKintsugi: themeId === "kintsugi"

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
    readonly property bool batPlugged: batCharging && batPct >= 98

    // Reactive network state (Ethernet > Wi-Fi > Disconnected)
    readonly property var netInfo: {
        var devs = Networking.devices ? Networking.devices.values : [];
        var wifiDev = null;
        for (var i = 0; i < devs.length; i++) {
            var d = devs[i];
            if (!d) continue;
            if (d.type === DeviceType.Wired && d.connected)
                return { kind: "ethernet", icon: "󰈀", connected: true };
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
            return { kind: "wifi", icon: ico, connected: true };
        }
        return { kind: "disconnected", icon: "󰤭", connected: false };
    }

    function toggleBar() {
        tb.barVisible = !tb.barVisible;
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
        var mapped = (appClass === "firefoxdeveloperedition") ? "firefox-developer-edition" : appClass;
        var entry = DesktopEntries.heuristicLookup(mapped);
        if (entry && entry.icon)
            return Quickshell.iconPath(entry.icon, true);
        return Quickshell.iconPath(mapped.toLowerCase(), true);
    }

    function volIcon() {
        if (tb.volMuted || tb.volPct === 0) return "󰝟";
        if (tb.volPct < 35) return "󰕿";
        if (tb.volPct < 70) return "󰖀";
        return "󰕾";
    }

    function batIcon() {
        if (tb.batPlugged) return "󰚥";
        if (tb.batCharging) return "󰂄";
        var icons = ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"];
        var idx = Math.max(0, Math.min(10, Math.floor(tb.batPct / 10)));
        return icons[idx];
    }

    function setVolumeFraction(frac) {
        if (!tb.sink || !tb.sink.audio) return;
        var v = Math.max(0.0, Math.min(1.0, frac));
        tb.sink.audio.muted = false;
        tb.sink.audio.volume = v;
    }

    function toggleMute() {
        if (!tb.sink || !tb.sink.audio) return;
        tb.sink.audio.muted = !tb.sink.audio.muted;
    }

    function normalizeAddr(addr) {
        if (!addr) return "";
        return addr.startsWith("0x") ? addr : ("0x" + addr);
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

    function fullscreenWindow(addr) {
        var a = normalizeAddr(addr);
        if (!a) return;
        runProc.running = false;
        runProc.command = ["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({ window = 'address:" + a + "' })); hl.dispatch(hl.dsp.window.fullscreen(0))"];
        runProc.running = true;
    }

    function execSh(cmd) {
        runProc.command = ["sh", "-c", cmd];
        runProc.running = true;
    }

    SystemClock {
        id: sysClock
        enabled: tb.barVisible
        precision: SystemClock.Minutes
    }

    function formatTime() {
        var d = sysClock.date || new Date();
        var hh = (d.getHours() < 10 ? "0" : "") + d.getHours();
        var mm = (d.getMinutes() < 10 ? "0" : "") + d.getMinutes();
        return hh + ":" + mm;
    }

    function formatNumDate() {
        var d = sysClock.date || new Date();
        var mo = ((d.getMonth() + 1) < 10 ? "0" : "") + (d.getMonth() + 1);
        var dd = (d.getDate() < 10 ? "0" : "") + d.getDate();
        return mo + "." + dd;
    }

    function formatShortDate() {
        var d = sysClock.date || new Date();
        var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        var dd = (d.getDate() < 10 ? "0" : "") + d.getDate();
        return months[d.getMonth()] + " " + dd;
    }

    function mediaLabel(pl, maxLen) {
        if (!pl) return "";
        var title = pl.trackTitle || "";
        var artist = pl.trackArtist || "";
        var txt = (artist !== "" && title !== "") ? (title + " — " + artist) : title;
        if (txt.length > maxLen)
            return txt.slice(0, maxLen - 1) + "…";
        return txt;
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
    // UNIFIED THEME-DRIVEN TOP BAR (SUMI-INK · MONOLITH · KINTSUGI)
    // =====================================================================
    LazyLoader {
        active: tb.barVisible

        Variants {
            model: Quickshell.screens

            delegate: PanelWindow {
                id: barWin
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
                    top: tb.isSumi ? 0 : 8
                    left: tb.isSumi ? 0 : (tb.isMonolith ? 12 : 14)
                    right: tb.isSumi ? 0 : (tb.isMonolith ? 12 : 14)
                }

                implicitHeight: tb.isSumi ? 34 : (tb.isMonolith ? 36 : 38)

                Item {
                    anchors.fill: parent

                    // =====================================================
                    // THEME 1: SUMI-INK — FLAT MATTE BLACK BAR
                    // =====================================================
                    Rectangle {
                        visible: tb.isSumi
                        anchors.fill: parent
                        color: "#000000"

                        // 1px bottom hairline border
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: "#14FFFFFF"
                        }

                        // LEFT: Emblem + Taskbar + MPRIS
                        RowLayout {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 1
                            spacing: 0

                            // Crimson Launcher Crest
                            Rectangle {
                                Layout.fillHeight: true
                                Layout.preferredWidth: 42
                                color: sumiEmblemMa.containsMouse ? "#29dc2626" : "transparent"
                                Behavior on color { ColorAnimation { duration: 140 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "✦"
                                    color: sumiEmblemMa.containsMouse ? "#ece7df" : "#dc2626"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 14
                                    Behavior on color { ColorAnimation { duration: 140 } }
                                }

                                Rectangle {
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: 1
                                    color: "#14FFFFFF"
                                }

                                MouseArea {
                                    id: sumiEmblemMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(ev) {
                                        if (ev.button === Qt.RightButton)
                                            tb.execSh("~/.config/wlogout/logout-simple.sh");
                                        else if (ev.button === Qt.MiddleButton)
                                            tb.openThemePicker();
                                        else
                                            tb.execSh("qs -c switcher ipc call launcher toggle");
                                    }
                                }
                            }

                            // App Taskbar
                            RowLayout {
                                Layout.fillHeight: true
                                Layout.leftMargin: 8
                                Layout.rightMargin: 8
                                spacing: 4

                                Repeater {
                                    model: Hyprland.toplevels.values

                                    delegate: Item {
                                        id: sumiWin
                                        readonly property var ipcObj: modelData ? (modelData.lastIpcObject || {}) : {}
                                        readonly property string cls: ipcObj.class || ipcObj.initialClass || ((modelData && modelData.wayland) ? (modelData.wayland.appId || "") : "")
                                        readonly property string ico: tb.resolveIcon(cls)
                                        readonly property bool focused: modelData ? modelData.activated : false
                                        readonly property bool valid: modelData && modelData.workspace && modelData.workspace.id > 0

                                        visible: valid
                                        Layout.preferredWidth: valid ? 34 : 0
                                        Layout.preferredHeight: 27

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 5
                                            color: sumiWin.focused ? "#1AFFFFFF" : (sumiWinMa.containsMouse ? "#14FFFFFF" : "transparent")
                                            Behavior on color { ColorAnimation { duration: 130 } }

                                            IconImage {
                                                anchors.centerIn: parent
                                                visible: sumiWin.ico !== ""
                                                source: sumiWin.ico
                                                implicitSize: 19
                                                opacity: sumiWin.focused ? 1.0 : (sumiWinMa.containsMouse ? 1.0 : 0.65)
                                                mipmap: true
                                                Behavior on opacity { NumberAnimation { duration: 140 } }
                                            }

                                            Rectangle {
                                                anchors.bottom: parent.bottom
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                height: 2
                                                color: sumiWin.focused ? "#dc2626" : "transparent"
                                                Behavior on color { ColorAnimation { duration: 140 } }
                                            }

                                            MouseArea {
                                                id: sumiWinMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: function(ev) {
                                                    if (!modelData) return;
                                                    if (ev.button === Qt.MiddleButton)
                                                        tb.closeWindow(modelData.address);
                                                    else if (ev.button === Qt.RightButton)
                                                        tb.fullscreenWindow(modelData.address);
                                                    else
                                                        tb.focusWindow(modelData.address);
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // MPRIS Media (left of center in Sumi-Ink)
                            Item {
                                id: sumiMediaBox
                                readonly property var pl: tb.activePlayer()
                                readonly property bool active: pl !== null && (pl.trackTitle || "") !== ""
                                visible: active
                                Layout.fillHeight: true
                                Layout.preferredWidth: active ? (sumiMediaTxt.implicitWidth + 26) : 0

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: 1
                                    color: "#14FFFFFF"
                                }

                                Text {
                                    id: sumiMediaTxt
                                    anchors.centerIn: parent
                                    text: {
                                        if (!sumiMediaBox.active) return "";
                                        var prefix = sumiMediaBox.pl.isPlaying ? "♪  " : "‖  ";
                                        return prefix + tb.mediaLabel(sumiMediaBox.pl, 28);
                                    }
                                    color: sumiMediaMa.containsMouse ? "#dc2626" : ((sumiMediaBox.pl && sumiMediaBox.pl.isPlaying) ? "#ece7df" : "#7a7572")
                                    font.family: "Inter"
                                    font.pixelSize: 13
                                    font.italic: sumiMediaBox.pl ? !sumiMediaBox.pl.isPlaying : false
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                }

                                MouseArea {
                                    id: sumiMediaMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: {
                                        if (!sumiMediaBox.active) return;
                                        var p = sumiMediaBox.mapToItem(null, Math.round(sumiMediaBox.width / 2), 0);
                                        tb.mediaHoverEnter(barWin.modelData, barWin.margins.left + Math.round(p.x), barWin.margins.top + barWin.implicitHeight);
                                    }
                                    onExited: tb.mediaHoverExit()
                                    onClicked: function(ev) {
                                        var pl = sumiMediaBox.pl;
                                        if (ev.button === Qt.RightButton) { if (pl) pl.next(); }
                                        else if (ev.button === Qt.MiddleButton) { if (pl) pl.togglePlaying(); }
                                        else tb.toggleMusic();
                                    }
                                }
                            }
                        }

                        // CENTER: Monospace Clock HH:MM | MM.DD
                        Item {
                            anchors.centerIn: parent
                            height: parent.height
                            width: sumiClockRow.implicitWidth + 32

                            Row {
                                id: sumiClockRow
                                anchors.centerIn: parent
                                spacing: 8

                                Text {
                                    text: tb.formatTime()
                                    color: "#ece7df"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                    font.bold: true
                                }

                                Text {
                                    text: "|"
                                    color: "#dc2626"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                    font.bold: true
                                }

                                Text {
                                    text: tb.formatNumDate()
                                    color: "#ece7df"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: tb.toggleClock()
                            }
                        }

                        // RIGHT: Volume · Network · Battery · Tray · Notifications
                        RowLayout {
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 1
                            spacing: 0

                            // Volume
                            Rectangle {
                                Layout.fillHeight: true
                                Layout.preferredWidth: sumiVolRow.implicitWidth + 20
                                color: sumiVolMa.containsMouse ? "#0FFFFFFF" : "transparent"

                                Row {
                                    id: sumiVolRow
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Text {
                                        text: tb.volIcon()
                                        color: tb.volMuted ? "#7a7572" : "#ece7df"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                    }

                                    Text {
                                        text: tb.volMuted ? "MUTE" : (tb.volPct + "%")
                                        color: tb.volMuted ? "#7a7572" : "#ece7df"
                                        font.family: "Inter"
                                        font.pixelSize: 13
                                    }
                                }

                                MouseArea {
                                    id: sumiVolMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(ev) {
                                        if (ev.button === Qt.RightButton) tb.toggleAudio();
                                        else tb.toggleMute();
                                    }
                                    onWheel: function(w) {
                                        var step = (w.angleDelta.y > 0) ? 0.05 : -0.05;
                                        tb.setVolumeFraction((tb.volPct / 100.0) + step);
                                    }
                                }
                            }

                            // Network
                            Rectangle {
                                Layout.fillHeight: true
                                Layout.preferredWidth: 34
                                color: sumiNetMa.containsMouse ? "#0FFFFFFF" : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: tb.netInfo.icon
                                    color: tb.netInfo.connected ? "#ece7df" : "#7a7572"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 14
                                }

                                MouseArea {
                                    id: sumiNetMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(ev) {
                                        if (ev.button === Qt.RightButton) tb.execSh("nm-connection-editor");
                                        else tb.toggleWifi();
                                    }
                                }
                            }

                            // Battery
                            Rectangle {
                                readonly property bool crit: !tb.batCharging && tb.batPct >= 0 && tb.batPct <= 12
                                readonly property bool warn: !tb.batCharging && tb.batPct > 12 && tb.batPct <= 25
                                visible: tb.batPct >= 0
                                Layout.fillHeight: true
                                Layout.preferredWidth: sumiBatRow.implicitWidth + 20
                                color: crit ? "#dc2626" : (sumiBatMa.containsMouse ? "#0FFFFFFF" : "transparent")

                                Row {
                                    id: sumiBatRow
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Text {
                                        text: tb.batIcon()
                                        color: parent.parent.crit ? "#ffffff" : (tb.batCharging ? "#4ade80" : (parent.parent.warn ? "#f59e0b" : "#ece7df"))
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                    }

                                    Text {
                                        text: tb.batPct + "%"
                                        color: parent.parent.crit ? "#ffffff" : (tb.batCharging ? "#4ade80" : (parent.parent.warn ? "#f59e0b" : "#ece7df"))
                                        font.family: "Inter"
                                        font.pixelSize: 13
                                    }
                                }

                                MouseArea {
                                    id: sumiBatMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                }
                            }

                            // Live Pomodoro Countdown (auto-hides when idle)
                            Rectangle {
                                visible: tb.focusLabel !== ""
                                Layout.fillHeight: true
                                Layout.preferredWidth: visible ? (sumiFocRow.implicitWidth + 20) : 0
                                color: tb.focusRunning ? "#22dc2626" : (sumiFocMa.containsMouse ? "#12FFFFFF" : "transparent")

                                Rectangle {
                                    anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                    width: 1; color: "#14FFFFFF"
                                }

                                Row {
                                    id: sumiFocRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "󰔟"
                                        color: tb.focusRunning ? "#dc2626" : "#9e9a93"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: tb.focusLabel
                                        color: "#ece7df"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 12
                                        font.bold: tb.focusRunning
                                    }
                                }

                                MouseArea {
                                    id: sumiFocMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(ev) {
                                        if (ev.button === Qt.RightButton) tb.toggleFocusRun();
                                        else tb.toggleFocus();
                                    }
                                }
                            }

                            // Caffeine Toggle (Stay Awake / Auto Sleep)
                            Rectangle {
                                Layout.fillHeight: true
                                Layout.preferredWidth: 34
                                color: tb.caffeineActive ? "#24dc2626" : (sumiCafMa.containsMouse ? "#12FFFFFF" : "transparent")
                                Behavior on color { ColorAnimation { duration: 130 } }

                                Rectangle {
                                    anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                    width: 1; color: "#14FFFFFF"
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: tb.caffeineActive ? "󰅶" : "󰛊"
                                    color: tb.caffeineActive ? "#dc2626" : (sumiCafMa.containsMouse ? "#ece7df" : "#7a7572")
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 14
                                }

                                MouseArea {
                                    id: sumiCafMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: tb.toggleCaffeine()
                                }
                            }

                            // System Tray (background apps: Discord, qBittorrent, Remmina, OBS, etc.)
                            TrayStrip {
                                fullHeightDivider: true
                                dividerColor: "#14FFFFFF"
                                hoverBg: "#18FFFFFF"
                                activeBg: "#28dc2626"
                                accentColor: "#dc2626"
                                textColor: "#ece7df"
                                pillRadius: 2
                                itemWidth: 26
                                itemHeight: 26
                                horizontalPadding: 6
                                onOpenMenu: function(item, ax) { tb.openTrayMenu(item, ax); }
                            }

                            // Notification Bell
                            Rectangle {
                                readonly property bool hasUnread: !tb.dndActive && tb.unreadCount > 0
                                Layout.fillHeight: true
                                Layout.preferredWidth: sumiBellRow.implicitWidth + 28
                                color: sumiBellMa.containsMouse ? "#29dc2626" : "transparent"
                                Behavior on color { ColorAnimation { duration: 140 } }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: 1
                                    color: "#14FFFFFF"
                                }

                                Row {
                                    id: sumiBellRow
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: tb.dndActive ? "󰂛" : (tb.noPopupsActive ? "󰂟" : (tb.unreadCount > 0 ? "󱅫" : "󰂚"))
                                        color: sumiBellMa.containsMouse ? "#ece7df" : (parent.parent.hasUnread ? "#dc2626" : "#7a7572")
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 14
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: parent.parent.hasUnread
                                        text: String(tb.unreadCount)
                                        color: sumiBellMa.containsMouse ? "#ece7df" : "#dc2626"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 12
                                        font.bold: true
                                    }
                                }

                                MouseArea {
                                    id: sumiBellMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(ev) {
                                        if (ev.button === Qt.RightButton) tb.toggleDnd();
                                        else tb.toggleNotifications();
                                    }
                                }
                            }
                        }
                    }

                    // =====================================================
                    // THEME 2: MONOLITH — UNIFIED FLOATING SMOKED-GLASS BAR
                    // =====================================================
                    Rectangle {
                        visible: tb.isMonolith
                        anchors.fill: parent
                        radius: 14
                        color: "#CC0A0A0D"
                        border.width: 1
                        border.color: "#1AFFFFFF"

                        // Subtle inset top specular highlight
                        Rectangle {
                            anchors.top: parent.top
                            anchors.topMargin: 1
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            height: 1
                            color: "#12FFFFFF"
                        }

                        // LEFT: Launcher Orb + App Taskbar
                        RowLayout {
                            anchors.left: parent.left
                            anchors.leftMargin: 6
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            spacing: 6

                            Rectangle {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 26
                                radius: 9
                                color: monoEmblemMa.containsMouse ? "#f4f1ea" : "#12FFFFFF"
                                Behavior on color { ColorAnimation { duration: 150 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "✦"
                                    color: monoEmblemMa.containsMouse ? "#09090b" : "#f4f1ea"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 14
                                }

                                MouseArea {
                                    id: monoEmblemMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(ev) {
                                        if (ev.button === Qt.RightButton)
                                            tb.execSh("~/.config/wlogout/logout-simple.sh");
                                        else if (ev.button === Qt.MiddleButton)
                                            tb.openThemePicker();
                                        else
                                            tb.execSh("qs -c switcher ipc call launcher toggle");
                                    }
                                }
                            }

                            RowLayout {
                                spacing: 4

                                Repeater {
                                    model: Hyprland.toplevels.values

                                    delegate: Item {
                                        id: monoWin
                                        readonly property var ipcObj: modelData ? (modelData.lastIpcObject || {}) : {}
                                        readonly property string cls: ipcObj.class || ipcObj.initialClass || ((modelData && modelData.wayland) ? (modelData.wayland.appId || "") : "")
                                        readonly property string ico: tb.resolveIcon(cls)
                                        readonly property bool focused: modelData ? modelData.activated : false
                                        readonly property bool valid: modelData && modelData.workspace && modelData.workspace.id > 0

                                        visible: valid
                                        Layout.preferredWidth: valid ? 32 : 0
                                        Layout.preferredHeight: 26

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 9
                                            color: monoWin.focused ? "#1Ff4f1ea" : (monoWinMa.containsMouse ? "#14FFFFFF" : "transparent")
                                            Behavior on color { ColorAnimation { duration: 140 } }

                                            IconImage {
                                                anchors.centerIn: parent
                                                visible: monoWin.ico !== ""
                                                source: monoWin.ico
                                                implicitSize: 18
                                                opacity: monoWin.focused ? 1.0 : (monoWinMa.containsMouse ? 1.0 : 0.62)
                                                mipmap: true
                                                Behavior on opacity { NumberAnimation { duration: 140 } }
                                            }

                                            Rectangle {
                                                anchors.bottom: parent.bottom
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                width: monoWin.focused ? 16 : 0
                                                height: 2
                                                radius: 1
                                                color: "#f4f1ea"
                                                Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutExpo } }
                                            }

                                            MouseArea {
                                                id: monoWinMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: function(ev) {
                                                    if (!modelData) return;
                                                    if (ev.button === Qt.MiddleButton)
                                                        tb.closeWindow(modelData.address);
                                                    else if (ev.button === Qt.RightButton)
                                                        tb.fullscreenWindow(modelData.address);
                                                    else
                                                        tb.focusWindow(modelData.address);
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // CENTER: Clock + Auto-Expanding Media
                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 10

                            Item {
                                Layout.preferredWidth: monoClockRow.implicitWidth + 12
                                Layout.preferredHeight: 28

                                Row {
                                    id: monoClockRow
                                    anchors.centerIn: parent
                                    spacing: 8

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: tb.formatTime()
                                        color: "#f4f1ea"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                        font.bold: true
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: tb.formatNumDate()
                                        color: "#74706a"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                        font.bold: true
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: tb.toggleClock()
                                }
                            }

                            RowLayout {
                                id: monoMediaBox
                                readonly property var pl: tb.activePlayer()
                                readonly property bool active: pl !== null && (pl.trackTitle || "") !== ""
                                visible: active
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 1
                                    Layout.preferredHeight: 14
                                    color: "#17FFFFFF"
                                }

                                Item {
                                    id: monoMediaBtn
                                    Layout.preferredWidth: monoMediaTxt.implicitWidth + 4
                                    Layout.preferredHeight: 28

                                    Text {
                                        id: monoMediaTxt
                                        anchors.centerIn: parent
                                        text: {
                                            if (!monoMediaBox.active) return "";
                                            var prefix = monoMediaBox.pl.isPlaying ? "♪ " : "‖ ";
                                            return prefix + tb.mediaLabel(monoMediaBox.pl, 24);
                                        }
                                        color: (monoMediaBox.pl && monoMediaBox.pl.isPlaying) ? "#f4f1ea" : "#b6b2aa"
                                        font.family: "Inter"
                                        font.pixelSize: 12
                                        font.italic: monoMediaBox.pl ? !monoMediaBox.pl.isPlaying : false
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: {
                                            if (!monoMediaBox.active) return;
                                            var p = monoMediaBtn.mapToItem(null, Math.round(monoMediaBtn.width / 2), 0);
                                            tb.mediaHoverEnter(barWin.modelData, barWin.margins.left + Math.round(p.x), barWin.margins.top + barWin.implicitHeight);
                                        }
                                        onExited: tb.mediaHoverExit()
                                        onClicked: function(ev) {
                                            var pl = monoMediaBox.pl;
                                            if (ev.button === Qt.RightButton) { if (pl) pl.next(); }
                                            else if (ev.button === Qt.MiddleButton) { if (pl) pl.togglePlaying(); }
                                            else tb.toggleMusic();
                                        }
                                    }
                                }
                            }
                        }

                        // RIGHT: Volume · Network · Battery · Theme Mark · Notify Bell
                        RowLayout {
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            spacing: 3

                            // Volume
                            Rectangle {
                                Layout.preferredWidth: monoVolRow.implicitWidth + 16
                                Layout.preferredHeight: 26
                                radius: 9
                                color: monoVolMa.containsMouse ? "#14FFFFFF" : "transparent"
                                Behavior on color { ColorAnimation { duration: 140 } }

                                Row {
                                    id: monoVolRow
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: tb.volIcon()
                                        color: tb.volMuted ? "#dc2626" : (monoVolMa.containsMouse ? "#f4f1ea" : "#b6b2aa")
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: !tb.volMuted
                                        text: tb.volPct + "%"
                                        color: monoVolMa.containsMouse ? "#f4f1ea" : "#b6b2aa"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 12
                                    }
                                }

                                MouseArea {
                                    id: monoVolMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(ev) {
                                        if (ev.button === Qt.RightButton) tb.toggleAudio();
                                        else tb.toggleMute();
                                    }
                                    onWheel: function(w) {
                                        var step = (w.angleDelta.y > 0) ? 0.05 : -0.05;
                                        tb.setVolumeFraction((tb.volPct / 100.0) + step);
                                    }
                                }
                            }

                            // Network
                            Rectangle {
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 26
                                radius: 9
                                color: monoNetMa.containsMouse ? "#14FFFFFF" : "transparent"
                                Behavior on color { ColorAnimation { duration: 140 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: tb.netInfo.icon
                                    color: tb.netInfo.connected ? (monoNetMa.containsMouse ? "#f4f1ea" : "#b6b2aa") : "#68655f"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                MouseArea {
                                    id: monoNetMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(ev) {
                                        if (ev.button === Qt.RightButton) tb.execSh("nm-connection-editor");
                                        else tb.toggleWifi();
                                    }
                                }
                            }

                            // Battery
                            Rectangle {
                                readonly property bool crit: !tb.batCharging && tb.batPct >= 0 && tb.batPct <= 12
                                readonly property bool warn: !tb.batCharging && tb.batPct > 12 && tb.batPct <= 25
                                visible: tb.batPct >= 0
                                Layout.preferredWidth: monoBatRow.implicitWidth + 16
                                Layout.preferredHeight: 26
                                radius: 9
                                color: crit ? "#dc2626" : (monoBatMa.containsMouse ? "#14FFFFFF" : "transparent")
                                Behavior on color { ColorAnimation { duration: 140 } }

                                Row {
                                    id: monoBatRow
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: tb.batIcon()
                                        color: parent.parent.crit ? "#f4f1ea" : (tb.batCharging ? "#4ade80" : (parent.parent.warn ? "#f59e0b" : (monoBatMa.containsMouse ? "#f4f1ea" : "#b6b2aa")))
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: tb.batPct + "%"
                                        color: parent.parent.crit ? "#f4f1ea" : (tb.batCharging ? "#4ade80" : (parent.parent.warn ? "#f59e0b" : (monoBatMa.containsMouse ? "#f4f1ea" : "#b6b2aa")))
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 12
                                    }
                                }

                                MouseArea {
                                    id: monoBatMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                }
                            }

                            // Live Pomodoro Countdown (auto-hides when idle)
                            Rectangle {
                                visible: tb.focusLabel !== ""
                                Layout.preferredWidth: visible ? (monoFocRow.implicitWidth + 16) : 0
                                Layout.preferredHeight: 26
                                radius: 9
                                color: tb.focusRunning ? "#f4f1ea" : (monoFocMa.containsMouse ? "#1EFFFFFF" : "#10FFFFFF")

                                Row {
                                    id: monoFocRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "󰔟"
                                        color: tb.focusRunning ? "#09090b" : "#b6b2aa"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 12
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: tb.focusLabel
                                        color: tb.focusRunning ? "#09090b" : "#f4f1ea"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 12
                                        font.bold: true
                                    }
                                }

                                MouseArea {
                                    id: monoFocMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(ev) {
                                        if (ev.button === Qt.RightButton) tb.toggleFocusRun();
                                        else tb.toggleFocus();
                                    }
                                }
                            }

                            // Caffeine Toggle (Stay Awake / Auto Sleep)
                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 26
                                radius: 9
                                color: tb.caffeineActive ? "#f4f1ea" : (monoCafMa.containsMouse ? "#14FFFFFF" : "transparent")
                                Behavior on color { ColorAnimation { duration: 140 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: tb.caffeineActive ? "󰅶" : "󰛊"
                                    color: tb.caffeineActive ? "#09090b" : (monoCafMa.containsMouse ? "#f4f1ea" : "#7a766e")
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                MouseArea {
                                    id: monoCafMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: tb.toggleCaffeine()
                                }
                            }

                            // System Tray (background apps)
                            TrayStrip {
                                dividerColor: "#14FFFFFF"
                                hoverBg: "#18FFFFFF"
                                activeBg: "#26FFFFFF"
                                accentColor: "#f4f1ea"
                                textColor: "#b6b2aa"
                                pillRadius: 8
                                itemWidth: 24
                                itemHeight: 26
                                onOpenMenu: function(item, ax) { tb.openTrayMenu(item, ax + 10); }
                            }

                            Rectangle {
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: 14
                                Layout.leftMargin: 3
                                Layout.rightMargin: 2
                                color: "#14FFFFFF"
                            }

                            // Theme Mark 零
                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 26
                                radius: 9
                                color: monoThemeMa.containsMouse ? "#f4f1ea" : "transparent"
                                Behavior on color { ColorAnimation { duration: 140 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "零"
                                    color: monoThemeMa.containsMouse ? "#09090b" : "#68655f"
                                    font.family: "Noto Sans CJK JP"
                                    font.pixelSize: 12
                                    font.bold: true
                                }

                                MouseArea {
                                    id: monoThemeMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(ev) {
                                        if (ev.button === Qt.RightButton) tb.toggleTheme();
                                        else tb.openThemePicker();
                                    }
                                }
                            }

                            // Notification Bell Pill
                            Rectangle {
                                id: monoBellPill
                                readonly property bool hasUnread: !tb.dndActive && tb.unreadCount > 0
                                Layout.preferredWidth: monoBellRow.implicitWidth + 18
                                Layout.preferredHeight: 26
                                radius: 9
                                color: hasUnread ? "#f4f1ea" : (monoBellMa.containsMouse ? "#24FFFFFF" : "#0FFFFFFF")
                                Behavior on color { ColorAnimation { duration: 150 } }

                                Row {
                                    id: monoBellRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: tb.dndActive ? "󰂛" : (tb.noPopupsActive ? "󰂟" : (tb.unreadCount > 0 ? "󱅫" : "󰂚"))
                                        color: monoBellPill.hasUnread ? "#09090b" : (tb.dndActive ? "#68655f" : (monoBellMa.containsMouse ? "#f4f1ea" : "#b6b2aa"))
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: monoBellPill.hasUnread
                                        text: String(tb.unreadCount)
                                        color: "#09090b"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 11
                                        font.bold: true
                                    }
                                }

                                MouseArea {
                                    id: monoBellMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(ev) {
                                        if (ev.button === Qt.RightButton) tb.toggleDnd();
                                        else tb.toggleNotifications();
                                    }
                                }
                            }
                        }
                    }

                    // =====================================================
                    // THEME 3: KINTSUGI — 3 URUSHI LACQUER & GOLD CAPSULES
                    // =====================================================
                    Item {
                        visible: tb.isKintsugi
                        anchors.fill: parent

                        // LEFT CAPSULE: Launcher + Live App Icons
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
                                                tb.execSh("~/.config/wlogout/logout-simple.sh");
                                            else if (ev.button === Qt.MiddleButton)
                                                tb.openThemePicker();
                                            else
                                                tb.execSh("qs -c switcher ipc call launcher toggle");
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
                                        readonly property string cls: ipcObj.class || ipcObj.initialClass || ((modelData && modelData.wayland) ? (modelData.wayland.appId || "") : "")
                                        readonly property string ico: tb.resolveIcon(cls)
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
                                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: function(ev) {
                                                    if (!modelData) return;
                                                    if (ev.button === Qt.MiddleButton)
                                                        tb.closeWindow(modelData.address);
                                                    else if (ev.button === Qt.RightButton)
                                                        tb.fullscreenWindow(modelData.address);
                                                    else
                                                        tb.focusWindow(modelData.address);
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // CENTER KINTSUGI PILL: Clock · Date · Live Media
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
                                    text: tb.formatTime()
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
                                    text: tb.formatShortDate()
                                    color: "#9e9484"
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                }

                                RowLayout {
                                    id: mediaInline
                                    readonly property var pl: tb.activePlayer()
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
                                            asynchronous: true
                                            sourceSize: Qt.size(36, 36)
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
                                property bool overMedia: false
                                function syncMediaHover(mx) {
                                    var nowOver = mediaInline.visible && mx >= (mediaInline.mapToItem(centerMa, 0, 0).x - 6);
                                    if (nowOver && !overMedia) {
                                        overMedia = true;
                                        var p = mediaInline.mapToItem(null, Math.round(mediaInline.width / 2), 0);
                                        tb.mediaHoverEnter(barWin.modelData, barWin.margins.left + Math.round(p.x), barWin.margins.top + barWin.implicitHeight);
                                    } else if (!nowOver && overMedia) {
                                        overMedia = false;
                                        tb.mediaHoverExit();
                                    }
                                }
                                onEntered: syncMediaHover(mouseX)
                                onPositionChanged: function(ev) { syncMediaHover(ev.x); }
                                onExited: {
                                    if (overMedia) {
                                        overMedia = false;
                                        tb.mediaHoverExit();
                                    }
                                }
                                onClicked: function(ev) {
                                    var pl = tb.activePlayer();
                                    if (pl && (pl.trackTitle || "") !== "") {
                                        if (ev.button === Qt.RightButton) pl.next();
                                        else if (ev.button === Qt.MiddleButton) pl.togglePlaying();
                                        else tb.toggleMusic();
                                    } else {
                                        tb.toggleClock();
                                    }
                                }
                            }
                        }

                        // RIGHT CAPSULE: Audio · Network · Battery · Theme · Notify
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
                                            text: tb.volIcon()
                                            color: tb.volMuted ? "#dc2626" : "#d4b16a"
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 13
                                        }

                                        Text {
                                            text: tb.volMuted ? "MUTE" : (tb.volPct + "%")
                                            color: tb.volMuted ? "#8e8475" : "#e8e0d2"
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
                                            if (ev.button === Qt.RightButton) tb.toggleAudio();
                                            else tb.toggleMute();
                                        }
                                        onWheel: function(w) {
                                            var step = (w.angleDelta.y > 0) ? 0.05 : -0.05;
                                            tb.setVolumeFraction((tb.volPct / 100.0) + step);
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 26
                                    radius: 8
                                    color: kinNetMa.containsMouse ? "#18d4b16a" : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: tb.netInfo.icon
                                        color: tb.netInfo.connected ? "#d4b16a" : "#686157"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                    }

                                    MouseArea {
                                        id: kinNetMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: function(ev) {
                                            if (ev.button === Qt.RightButton) tb.execSh("nm-connection-editor");
                                            else tb.toggleWifi();
                                        }
                                    }
                                }

                                Rectangle {
                                    visible: tb.batPct >= 0
                                    Layout.preferredWidth: batRow.implicitWidth + 12
                                    Layout.preferredHeight: 26
                                    radius: 8
                                    color: "transparent"

                                    Row {
                                        id: batRow
                                        anchors.centerIn: parent
                                        spacing: 5

                                        Text {
                                            text: tb.batIcon()
                                            color: tb.batCharging ? "#e8cf9a" : (tb.batPct <= 15 ? "#dc2626" : "#b8ab96")
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 13
                                        }

                                        Text {
                                            text: tb.batPct + "%"
                                            color: tb.batCharging ? "#e8cf9a" : "#e8e0d2"
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 12
                                        }
                                    }
                                }

                                // System Tray (background apps)
                                TrayStrip {
                                    dividerColor: "#26d4b16a"
                                    hoverBg: "#18d4b16a"
                                    activeBg: "#28d4b16a"
                                    accentColor: "#e8cf9a"
                                    textColor: "#e8e0d2"
                                    pillRadius: 8
                                    itemWidth: 24
                                    itemHeight: 26
                                    onOpenMenu: function(item, ax) { tb.openTrayMenu(item, ax + 12); }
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
                                            if (ev.button === Qt.RightButton) tb.toggleTheme();
                                            else tb.openThemePicker();
                                        }
                                    }
                                }

                                Rectangle {
                                    id: bellPill
                                    readonly property bool hasUnread: !tb.dndActive && tb.unreadCount > 0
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
                                            text: tb.dndActive ? "󰂛" : (tb.noPopupsActive ? "󰂟" : (tb.unreadCount > 0 ? "󱅫" : "󰂚"))
                                            color: bellPill.hasUnread ? "#0b0a08" : (tb.dndActive ? "#686157" : "#e8e0d2")
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 13
                                        }

                                        Text {
                                            visible: bellPill.hasUnread
                                            text: String(tb.unreadCount)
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
                                            if (ev.button === Qt.RightButton) tb.toggleDnd();
                                            else tb.toggleNotifications();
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
}
