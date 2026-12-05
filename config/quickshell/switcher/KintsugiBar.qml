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
    signal openThemePicker()
    signal toggleTheme()

    property bool deckOpen: false
    property int brightPct: 70
    property bool nightLightOn: false
    property bool codingModeOn: false
    property int clockSecTick: 0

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

    function setBrightness(pct) {
        var clamped = Math.max(5, Math.min(100, Math.round(pct)));
        kb.brightPct = clamped;
        brightSetProc.command = ["brightnessctl", "-q", "set", clamped + "%"];
        brightSetProc.running = true;
    }

    function refreshDeckState() {
        stateSyncProc.running = true;
    }

    function toggleDeck() {
        kb.deckOpen = !kb.deckOpen;
        if (kb.deckOpen) {
            kb.clockSecTick++;
            kb.refreshDeckState();
        }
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
        precision: kb.deckOpen ? SystemClock.Seconds : SystemClock.Minutes
    }

    function formatTime(showSeconds) {
        var d = sysClock.date || new Date();
        var hh = (d.getHours() < 10 ? "0" : "") + d.getHours();
        var mm = (d.getMinutes() < 10 ? "0" : "") + d.getMinutes();
        if (!showSeconds) return hh + ":" + mm;
        var ss = (d.getSeconds() < 10 ? "0" : "") + d.getSeconds();
        return hh + ":" + mm + ":" + ss;
    }

    function formatShortDate() {
        var d = sysClock.date || new Date();
        var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        var dd = (d.getDate() < 10 ? "0" : "") + d.getDate();
        return months[d.getMonth()] + " " + dd;
    }

    function formatFullDate() {
        var d = sysClock.date || new Date();
        var days = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
        var months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
        return days[d.getDay()] + " · " + months[d.getMonth()] + " " + d.getDate();
    }

    Process {
        id: runProc
        running: false
    }

    Process {
        id: brightSetProc
        running: false
    }

    Process {
        id: stateSyncProc
        running: false
        command: [
            "sh", "-c",
            "b=$(brightnessctl -m 2>/dev/null | awk -F, '{gsub(/%/,\"\",$4); print $4}'); " +
            "n=$(pgrep -x hyprsunset >/dev/null && echo 1 || echo 0); " +
            "c=$(test \"$(hyprctl getoption animations:enabled -j 2>/dev/null | jq -r .int)\" = \"0\" && echo 1 || echo 0); " +
            "printf '%s %s %s\\n' \"${b:-70}\" \"$n\" \"$c\""
        ]
        stdout: SplitParser {
            onRead: function(line) {
                var parts = line.trim().split(" ");
                if (parts.length >= 3) {
                    kb.brightPct = parseInt(parts[0], 10) || 70;
                    kb.nightLightOn = (parts[1] === "1");
                    kb.codingModeOn = (parts[2] === "1");
                }
            }
        }
    }

    // Refresh toplevels when Hyprland focus changes (event-driven)
    Connections {
        target: Hyprland
        function onActiveToplevelChanged() { Hyprland.refreshToplevels(); }
    }

    Component.onCompleted: {
        Hyprland.refreshToplevels();
        kb.refreshDeckState();
    }

    // =====================================================================
    // TOP URUSHI LACQUER & GOLD-SEAM BAR (ONE PER SCREEN)
    // =====================================================================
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

                        // Antique Gold Launcher Orb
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
                                font.family: "CaskaydiaCove Nerd Font"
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

                        // Subtle gold separator when windows exist
                        Rectangle {
                            visible: Hyprland.toplevels.values.length > 0
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 14
                            color: "#26d4b16a"
                        }

                        // Live Hyprland App Dock (clickable, gold active underline)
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

                                    // Gold active seam underline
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

                // ── CENTER KINTSUGI DYNAMIC ISLAND (CLICK TO MORPH OPEN DECK) ──
                Rectangle {
                    id: centerIsland
                    anchors.centerIn: parent
                    height: parent.height
                    width: centerRow.implicitWidth + 32
                    radius: 14
                    color: kb.deckOpen ? "#F2110F0B" : "#E60B0A08"
                    border.width: 1
                    border.color: (kb.deckOpen || centerMa.containsMouse) ? "#88d4b16a" : "#38d4b16a"

                    Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutExpo } }
                    Behavior on border.color { ColorAnimation { duration: 160 } }

                    // Hand-forged gold kintsugi top seam
                    Rectangle {
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(parent.width - 28, kb.deckOpen ? parent.width - 16 : 96)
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
                        Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutExpo } }
                    }

                    RowLayout {
                        id: centerRow
                        anchors.centerIn: parent
                        spacing: 10

                        // Clock
                        Text {
                            text: kb.formatTime(false)
                            color: "#f3ece0"
                            font.family: "CaskaydiaCove Nerd Font"
                            font.pixelSize: 13
                            font.bold: true
                        }

                        // Gold lacquer dot
                        Rectangle {
                            Layout.preferredWidth: 4
                            Layout.preferredHeight: 4
                            radius: 2
                            color: "#d4b16a"
                        }

                        // Date
                        Text {
                            text: kb.formatShortDate()
                            color: "#9e9484"
                            font.family: "CaskaydiaCove Nerd Font"
                            font.pixelSize: 12
                        }

                        // Auto-expanding compact live media indicator
                        RowLayout {
                            readonly property var pl: kb.activePlayer()
                            visible: pl !== null && (pl.trackTitle || "") !== ""
                            spacing: 7

                            Rectangle {
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: 12
                                color: "#33d4b16a"
                            }

                            ClippingRectangle {
                                visible: parent.pl && parent.pl.trackArtUrl && parent.pl.trackArtUrl !== ""
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                radius: 4
                                color: "#1c1914"

                                Image {
                                    anchors.fill: parent
                                    source: (parent.parent.pl && parent.parent.pl.trackArtUrl) ? parent.parent.pl.trackArtUrl : ""
                                    fillMode: Image.PreserveAspectCrop
                                    mipmap: true
                                }
                            }

                            Text {
                                Layout.maximumWidth: 160
                                text: parent.pl ? (parent.pl.trackTitle || "") : ""
                                color: (parent.pl && parent.pl.isPlaying) ? "#f3ece0" : "#8e8475"
                                font.family: "CaskaydiaCove Nerd Font"
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                        }
                    }

                    MouseArea {
                        id: centerMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: kb.toggleDeck()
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

                        // PipeWire Audio (scroll directly to adjust!)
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
                                    font.family: "CaskaydiaCove Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    text: kb.volMuted ? "MUTE" : (kb.volPct + "%")
                                    color: kb.volMuted ? "#8e8475" : "#e8e0d2"
                                    font.family: "CaskaydiaCove Nerd Font"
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

                        // UPower Battery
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
                                    font.family: "CaskaydiaCove Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    text: kb.batPct + "%"
                                    color: kb.batCharging ? "#e8cf9a" : "#e8e0d2"
                                    font.family: "CaskaydiaCove Nerd Font"
                                    font.pixelSize: 12
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 14
                            color: "#26d4b16a"
                        }

                        // Theme Deck Kanji Trigger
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

                        // Bespoke Notification Trigger (inverts antique gold on unread)
                        Rectangle {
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
                                    color: parent.parent.hasUnread ? "#0b0a08" : (kb.dndActive ? "#686157" : "#e8e0d2")
                                    font.family: "CaskaydiaCove Nerd Font"
                                    font.pixelSize: 13
                                }

                                Text {
                                    visible: parent.parent.hasUnread
                                    text: String(kb.unreadCount)
                                    color: "#0b0a08"
                                    font.family: "CaskaydiaCove Nerd Font"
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

    // =====================================================================
    // MORPHING EXPANDED KINTSUGI DECK (LAZYLOADED = 0 KB IDLE RAM)
    // =====================================================================
    LazyLoader {
        active: kb.deckOpen

        PanelWindow {
            id: deckWin

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-kintsugi-deck"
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
                anchors.fill: parent
                focus: true

                Keys.onEscapePressed: kb.deckOpen = false

                MouseArea {
                    anchors.fill: parent
                    onClicked: kb.deckOpen = false
                }

                Rectangle {
                    id: deckCard
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.topMargin: 52
                    width: 530
                    height: 192
                    radius: 18
                    color: "#EE0C0B09"
                    border.width: 1
                    border.color: "#44d4b16a"
                    opacity: 0
                    scale: 0.94

                    transform: Translate { id: deckSlide; y: -10 }

                    Component.onCompleted: {
                        opacity = 1;
                        scale = 1.0;
                    }

                    Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 210; easing.type: Easing.OutExpo } }

                    NumberAnimation {
                        target: deckSlide
                        property: "y"
                        from: -10
                        to: 0
                        duration: 210
                        easing.type: Easing.OutExpo
                        running: true
                    }

                    // Gold kintsugi top shimmer seam
                    Rectangle {
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 220
                        height: 2
                        radius: 1
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 0.3; color: "#cfae6b" }
                            GradientStop { position: 0.5; color: "#f5e1b0" }
                            GradientStop { position: 0.7; color: "#cfae6b" }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }

                    MouseArea { anchors.fill: parent }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 18

                        // ── LEFT: LIVE ALBUM MEDIA STAGE OR LIVE TIMEPIECE ──
                        Item {
                            id: deckMedia
                            readonly property var pl: kb.activePlayer()
                            readonly property bool hasMedia: pl !== null && (pl.trackTitle || "") !== ""
                            Layout.fillHeight: true
                            Layout.preferredWidth: 232

                            // Media view
                            RowLayout {
                                anchors.fill: parent
                                visible: deckMedia.hasMedia
                                spacing: 12

                                ClippingRectangle {
                                    Layout.preferredWidth: 96
                                    Layout.preferredHeight: 96
                                    Layout.alignment: Qt.AlignVCenter
                                    radius: 12
                                    color: "#181510"

                                    Image {
                                        anchors.fill: parent
                                        source: (deckMedia.pl && deckMedia.pl.trackArtUrl) ? deckMedia.pl.trackArtUrl : ""
                                        fillMode: Image.PreserveAspectCrop
                                        mipmap: true
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: !deckMedia.pl || !deckMedia.pl.trackArtUrl || deckMedia.pl.trackArtUrl === ""
                                        text: "♪"
                                        color: "#d4b16a"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 24
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 6

                                    Text {
                                        Layout.fillWidth: true
                                        text: deckMedia.pl ? (deckMedia.pl.trackTitle || "") : ""
                                        color: "#f3ece0"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 13
                                        font.bold: true
                                        maximumLineCount: 2
                                        wrapMode: Text.Wrap
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: deckMedia.pl ? (deckMedia.pl.trackArtist || deckMedia.pl.identity || "") : ""
                                        color: "#8e8475"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }

                                    Row {
                                        spacing: 6
                                        Rectangle {
                                            width: 28; height: 28; radius: 14
                                            color: dPrev.containsMouse ? "#22d4b16a" : "#12FFFFFF"
                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰒮"
                                                color: "#d4c9b8"
                                                font.family: "CaskaydiaCove Nerd Font"
                                                font.pixelSize: 13
                                            }
                                            MouseArea {
                                                id: dPrev; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: if (deckMedia.pl) deckMedia.pl.previous()
                                            }
                                        }
                                        Rectangle {
                                            width: 32; height: 28; radius: 14
                                            color: "#d4b16a"
                                            Text {
                                                anchors.centerIn: parent
                                                text: (deckMedia.pl && deckMedia.pl.isPlaying) ? "󰏤" : "󰐊"
                                                color: "#0b0a08"
                                                font.family: "CaskaydiaCove Nerd Font"
                                                font.pixelSize: 13
                                            }
                                            MouseArea {
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: if (deckMedia.pl) deckMedia.pl.togglePlaying()
                                            }
                                        }
                                        Rectangle {
                                            width: 28; height: 28; radius: 14
                                            color: dNext.containsMouse ? "#22d4b16a" : "#12FFFFFF"
                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰒭"
                                                color: "#d4c9b8"
                                                font.family: "CaskaydiaCove Nerd Font"
                                                font.pixelSize: 13
                                            }
                                            MouseArea {
                                                id: dNext; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: if (deckMedia.pl) deckMedia.pl.next()
                                            }
                                        }
                                    }
                                }
                            }

                            // Clean Live Timepiece when no media is playing
                            ColumnLayout {
                                anchors.fill: parent
                                visible: !deckMedia.hasMedia
                                spacing: 6

                                Item { Layout.fillHeight: true }

                                Text {
                                    text: kb.formatTime(true)
                                    color: "#f3ece0"
                                    font.family: "CaskaydiaCove Nerd Font"
                                    font.pixelSize: 34
                                    font.bold: true
                                }

                                Text {
                                    text: kb.formatFullDate()
                                    color: "#9e9484"
                                    font.family: "CaskaydiaCove Nerd Font"
                                    font.pixelSize: 12
                                }

                                Item { Layout.fillHeight: true }
                            }
                        }

                        // Vertical gold hairline divider
                        Rectangle {
                            Layout.fillHeight: true
                            Layout.preferredWidth: 1
                            color: "#22d4b16a"
                        }

                        // ── RIGHT: TACTILE SLIDERS + 3 HARDWARE PILLS ──
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 14

                            // Interactive Gold Volume Slider
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: kb.volMuted ? "󰝟" : "󰕾"
                                        color: kb.volMuted ? "#dc2626" : "#d4b16a"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 14
                                        MouseArea {
                                            anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                                            onClicked: kb.toggleMute()
                                        }
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: kb.volMuted ? "MUTE" : (kb.volPct + "%")
                                        color: "#c8beae"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 11
                                    }
                                }

                                Rectangle {
                                    id: volTrack
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 8
                                    radius: 4
                                    color: "#1CFFFFFF"

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        radius: 4
                                        width: kb.volMuted ? 0 : Math.round(parent.width * (kb.volPct / 100.0))
                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop { position: 0.0; color: "#a68545" }
                                            GradientStop { position: 1.0; color: "#f0d79a" }
                                        }
                                        Behavior on width { NumberAnimation { duration: 70 } }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.topMargin: -6
                                        anchors.bottomMargin: -6
                                        cursorShape: Qt.PointingHandCursor
                                        onPressed: function(ev) { kb.setVolumeFraction(ev.x / volTrack.width); }
                                        onPositionChanged: function(ev) { if (pressed) kb.setVolumeFraction(ev.x / volTrack.width); }
                                    }
                                }
                            }

                            // Interactive Ivory Brightness Slider
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: "󰃠"
                                        color: "#e8e0d2"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 14
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: kb.brightPct + "%"
                                        color: "#c8beae"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 11
                                    }
                                }

                                Rectangle {
                                    id: brTrack
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 8
                                    radius: 4
                                    color: "#1CFFFFFF"

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        radius: 4
                                        width: Math.round(parent.width * (kb.brightPct / 100.0))
                                        color: "#f3ece0"
                                        Behavior on width { NumberAnimation { duration: 70 } }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.topMargin: -6
                                        anchors.bottomMargin: -6
                                        cursorShape: Qt.PointingHandCursor
                                        onPressed: function(ev) { kb.setBrightness((ev.x / brTrack.width) * 100); }
                                        onPositionChanged: function(ev) { if (pressed) kb.setBrightness((ev.x / brTrack.width) * 100); }
                                    }
                                }
                            }

                            // 3 Minimal Hardware Action Pills
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                // Night Light
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 34
                                    radius: 10
                                    color: kb.nightLightOn ? "#d4b16a" : (nlMa.containsMouse ? "#1Fd4b16a" : "#12FFFFFF")
                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰖔"
                                        color: kb.nightLightOn ? "#0b0a08" : "#d4c9b8"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 15
                                    }
                                    MouseArea {
                                        id: nlMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            kb.nightLightOn = !kb.nightLightOn;
                                            if (kb.nightLightOn)
                                                kb.execSh("setsid -f hyprsunset -t 4200 >/dev/null 2>&1");
                                            else
                                                kb.execSh("pkill -x hyprsunset");
                                        }
                                    }
                                }

                                // Coding / Zero-FX Mode
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 34
                                    radius: 10
                                    color: kb.codingModeOn ? "#d4b16a" : (cdMa.containsMouse ? "#1Fd4b16a" : "#12FFFFFF")
                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰨞"
                                        color: kb.codingModeOn ? "#0b0a08" : "#d4c9b8"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 15
                                    }
                                    MouseArea {
                                        id: cdMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            kb.codingModeOn = !kb.codingModeOn;
                                            kb.execSh("~/.config/personal_scripts/hypr-profile " + (kb.codingModeOn ? "coding" : "normal"));
                                        }
                                    }
                                }

                                // Power Menu
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 34
                                    radius: 10
                                    color: pwMa.containsMouse ? "#38dc2626" : "#12FFFFFF"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰐥"
                                        color: pwMa.containsMouse ? "#ef4444" : "#d4c9b8"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 15
                                    }
                                    MouseArea {
                                        id: pwMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            kb.deckOpen = false;
                                            kb.execSh("~/.config/wlogout/logout-simple.sh");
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
