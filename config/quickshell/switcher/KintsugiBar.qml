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
                var cls = obj.class || obj.initialClass || "";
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
        runProc.command = ["sh", "-c", cmd];
        runProc.running = true;
    }

    function switchWorkspace(wsId) {
        execSh("hyprctl eval 'hl.dispatch(hl.dsp.focus({ workspace = " + wsId + " }))'");
    }

    function resolveIcon(cls) {
        var raw = (cls || "").trim();
        if (!raw) return "";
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
        var mos = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"];
        return pad2(now.getDate()) + " " + mos[now.getMonth()];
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
                    top: 0
                    left: 0
                    right: 0
                    bottom: 0
                }
                implicitHeight: 34
                color: "transparent"

                // Full-width razor-flat Seiji Stoneware Architectural Ledger
                Rectangle {
                    anchors.fill: parent
                    color: "#F00C1011"

                    // Full-width subtle stoneware hairline bottom rule
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 1
                        color: "#226CA8A2"
                    }

                    // Understated pale champagne-brass joinery accent under the left seal
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        width: 38
                        height: 1
                        color: "#B8CBB482"
                    }

                    // LEFT CHAMBER: Seal · Tabular Workspaces · Active Window
                    RowLayout {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        spacing: 0

                        // Flat 金 Launcher Stamp
                        Rectangle {
                            Layout.preferredWidth: 38
                            Layout.fillHeight: true
                            color: kbLaunchMa.containsMouse ? "#1D2A2C" : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }

                            Text {
                                anchors.centerIn: parent
                                text: "金"
                                color: kbLaunchMa.containsMouse ? "#ebe8e0" : "#cbb482"
                                font.family: "Noto Sans CJK JP"
                                font.pixelSize: 13
                                font.bold: true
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
                                    else kb.execSh("pkill -x rofi || rofi -show drun");
                                }
                            }
                        }

                        // Vertical joinery seam
                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            color: "#1F6CA8A2"
                        }

                        // Tabular Numbered Workspaces (01 .. 05+)
                        Repeater {
                            model: [1, 2, 3, 4, 5, 6, 7]

                            delegate: Rectangle {
                                id: kbWsCell
                                readonly property int wsId: modelData
                                readonly property bool active: kb.activeWorkspaceId() === wsId
                                readonly property bool occupied: kb.workspaceHasWindows(wsId)
                                visible: wsId <= 5 || active || occupied
                                Layout.preferredWidth: visible ? 32 : 0
                                Layout.fillHeight: true
                                color: active ? "#162123" : (kbWsMa.containsMouse ? "#121B1D" : "transparent")
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "0" + String(kbWsCell.wsId)
                                    color: kbWsCell.active ? "#ebe8e0" : (kbWsCell.occupied ? "#cbb482" : "#516060")
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                    font.bold: kbWsCell.active
                                }

                                // Crisp 2px patina-teal bottom rule on active workspace
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    height: kbWsCell.active ? 2 : 0
                                    color: "#6ca8a2"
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

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            color: "#1F6CA8A2"
                        }

                        // Active Window Readout (clean, flat, no pill)
                        Item {
                            id: kbWinCell
                            readonly property var info: kb.activeWindowInfo()
                            visible: info !== null && info.title !== ""
                            Layout.preferredWidth: visible ? (kbWinRow.implicitWidth + 24) : 0
                            Layout.fillHeight: true

                            Row {
                                id: kbWinRow
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 12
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
                                    width: Math.min(implicitWidth, 230)
                                    text: kbWinCell.info ? kbWinCell.info.title : ""
                                    color: "#b9c4c2"
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }

                    // CENTER QUIET MEDIA LEDGER (flat inline text, hidden when silent)
                    Item {
                        id: kbMediaCell
                        readonly property var pl: kb.activePlayer()
                        visible: pl !== null && (pl.trackTitle || "") !== ""
                        anchors.centerIn: parent
                        height: parent.height
                        width: kbMediaRow.implicitWidth + 20

                        Row {
                            id: kbMediaRow
                            anchors.centerIn: parent
                            spacing: 7

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: (kbMediaCell.pl && kbMediaCell.pl.isPlaying) ? "♪" : "󰏤"
                                color: "#6ca8a2"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 12
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, 240)
                                text: kbMediaCell.pl ? (kbMediaCell.pl.trackTitle || "") : ""
                                color: (kbMediaCell.pl && kbMediaCell.pl.isPlaying) ? "#ebe8e0" : "#6c7a79"
                                font.family: "Inter"
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onClicked: function(ev) {
                                var pl = kb.activePlayer();
                                if (!pl) return;
                                if (ev.button === Qt.RightButton) pl.next();
                                else if (ev.button === Qt.MiddleButton) pl.togglePlaying();
                                else kb.toggleMusic();
                            }
                        }
                    }

                    // RIGHT LEDGER CHAMBERS: Audio | Net | Bat | Tray | Clock | Theme | Bell
                    RowLayout {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        spacing: 0

                        // Audio cell
                        Rectangle {
                            Layout.preferredWidth: kbVolRow.implicitWidth + 20
                            Layout.fillHeight: true
                            color: kbVolMa.containsMouse ? "#152022" : "transparent"

                            Rectangle {
                                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                width: 1; color: "#1A6CA8A2"
                            }

                            Row {
                                id: kbVolRow
                                anchors.centerIn: parent
                                spacing: 6

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.volIcon()
                                    color: kb.volMuted ? "#cc6e66" : "#6ca8a2"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.volMuted ? "MUTE" : (kb.volPct + "%")
                                    color: kb.volMuted ? "#6c7a79" : "#d8dad6"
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

                        // Network cell
                        Rectangle {
                            Layout.preferredWidth: kbNetRow.implicitWidth + 18
                            Layout.fillHeight: true
                            color: kbNetMa.containsMouse ? "#152022" : "transparent"

                            Rectangle {
                                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                width: 1; color: "#1A6CA8A2"
                            }

                            Row {
                                id: kbNetRow
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.netInfo.icon
                                    color: kb.netInfo.connected ? "#6ca8a2" : "#59696b"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }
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

                        // Battery cell
                        Rectangle {
                            readonly property bool crit: !kb.batCharging && kb.batPct >= 0 && kb.batPct <= 12
                            readonly property bool warn: !kb.batCharging && kb.batPct > 12 && kb.batPct <= 25
                            visible: kb.batPct >= 0
                            Layout.preferredWidth: kbBatRow.implicitWidth + 20
                            Layout.fillHeight: true
                            color: crit ? "#33cc6e66" : "transparent"

                            Rectangle {
                                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                width: 1; color: "#1A6CA8A2"
                            }

                            Row {
                                id: kbBatRow
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.batIcon()
                                    color: parent.parent.crit ? "#de8982" : (kb.batCharging ? "#82b394" : (parent.parent.warn ? "#cbb482" : "#8e9e9c"))
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.batPct + "%"
                                    color: parent.parent.crit ? "#ebe8e0" : (kb.batCharging ? "#82b394" : "#d8dad6")
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                }
                            }
                        }

                        // Live Pomodoro Countdown (auto-hides when idle)
                        Rectangle {
                            visible: kb.focusLabel !== ""
                            Layout.preferredWidth: visible ? (kbFocRow.implicitWidth + 20) : 0
                            Layout.fillHeight: true
                            color: kb.focusRunning ? "#1B292B" : (kbFocMa.containsMouse ? "#152022" : "transparent")

                            Rectangle {
                                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                width: 1; color: "#1A6CA8A2"
                            }
                            Rectangle {
                                visible: kb.focusRunning
                                anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                height: 2; color: "#6ca8a2"
                            }

                            Row {
                                id: kbFocRow
                                anchors.centerIn: parent
                                spacing: 5
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰔟"
                                    color: kb.focusRunning ? "#6ca8a2" : "#8e9e9c"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.focusLabel
                                    color: "#ebe8e0"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                    font.bold: kb.focusRunning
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

                        // Caffeine Cell (Stay Awake / Auto Sleep)
                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.fillHeight: true
                            color: kb.caffeineActive ? "#1B292B" : (kbCafMa.containsMouse ? "#152022" : "transparent")
                            Behavior on color { ColorAnimation { duration: 120 } }

                            Rectangle {
                                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                width: 1; color: "#1A6CA8A2"
                            }

                            Rectangle {
                                visible: kb.caffeineActive
                                anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                height: 2; color: "#cbb482"
                            }

                            Text {
                                anchors.centerIn: parent
                                text: kb.caffeineActive ? "󰅶" : "󰛊"
                                color: kb.caffeineActive ? "#cbb482" : (kbCafMa.containsMouse ? "#ebe8e0" : "#6c7a79")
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

                        // System Tray (background apps)
                        TrayStrip {
                            fullHeightDivider: true
                            dividerColor: "#1A6CA8A2"
                            hoverBg: "#1A6CA8A2"
                            activeBg: "#2E6CA8A2"
                            accentColor: "#cbb482"
                            textColor: "#ebe8e0"
                            pillRadius: 2
                            itemWidth: 26
                            itemHeight: 26
                            horizontalPadding: 6
                            onOpenMenu: function(item, ax) { kb.openTrayMenu(item, ax); }
                        }

                        // Dedicated Right-Side Tabular Clock Chamber (distinct from center-clock themes)
                        Rectangle {
                            Layout.preferredWidth: kbClockRow.implicitWidth + 24
                            Layout.fillHeight: true
                            color: kbClockMa.containsMouse ? "#152022" : "transparent"

                            Rectangle {
                                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                width: 1; color: "#26CBB482"
                            }

                            Row {
                                id: kbClockRow
                                anchors.centerIn: parent
                                spacing: 8

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.formatTime()
                                    color: "#ebe8e0"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                    font.bold: true
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.formatShortDate()
                                    color: "#cbb482"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 10
                                }
                            }

                            MouseArea {
                                id: kbClockMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: kb.toggleClock()
                            }
                        }

                        // Notification Bell Cell
                        Rectangle {
                            id: kbBell
                            readonly property bool hasUnread: !kb.dndActive && kb.unreadCount > 0
                            Layout.preferredWidth: kbBellRow.implicitWidth + 24
                            Layout.fillHeight: true
                            color: kbBellMa.containsMouse ? "#152022" : "transparent"

                            Rectangle {
                                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                width: 1; color: "#1A6CA8A2"
                            }

                            // Crisp 2px top-edge patina bar when unread (zero loud glowing boxes)
                            Rectangle {
                                visible: kbBell.hasUnread
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 2
                                color: "#6ca8a2"
                            }

                            Row {
                                id: kbBellRow
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: kb.dndActive ? "󰂛" : (kb.unreadCount > 0 ? "󱅫" : "󰂚")
                                    color: kbBell.hasUnread ? "#6ca8a2" : (kb.dndActive ? "#516060" : "#9aa8a6")
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: kbBell.hasUnread
                                    text: String(kb.unreadCount)
                                    color: "#ebe8e0"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                    font.bold: true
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
