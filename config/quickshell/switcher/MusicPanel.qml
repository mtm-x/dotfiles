import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

Item {
    id: mp

    property string themeId: "sumi-ink"
    property color borderColor: "#1BFFFFFF"
    property int topMargin: 44

    readonly property bool isKintsugi: themeId === "kintsugi"
    readonly property color uiAccent: isKintsugi ? "#d4b16a" : "#f5f5f7"
    readonly property color uiAccentFg: isKintsugi ? "#0b0a08" : "#09090b"
    readonly property color surfaceBg: isKintsugi ? "#F20C0B09" : "#F00B0B0E"
    readonly property color cardBg: isKintsugi ? "#14d4b16a" : "#0DFFFFFF"
    readonly property color cardHoverBg: isKintsugi ? "#22d4b16a" : "#16FFFFFF"
    readonly property color fgMain: isKintsugi ? "#f3ece0" : "#f5f5f7"
    readonly property color fgMuted: isKintsugi ? "#9a9080" : "#86868b"
    readonly property string uiFont: "Inter"
    readonly property string monoFont: "JetBrainsMono Nerd Font"

    property bool open: false
    property int activeTab: 0 // 0: Queue, 1: Playlists, 2: Search

    // Live daemon state
    property bool daemonRunning: false
    property string playState: "stopped"
    property var currentTrack: null
    property real positionSecs: 0
    property real durationSecs: 0
    property bool seekable: false
    property int currentIndex: -1
    property bool shuffleOn: false
    property string repeatMode: "Off"
    property real volumeDb: 0.0
    property string eqPreset: "Jazz"
    property var queueItems: []

    // Playlists & Search state
    property var playlists: []
    property bool playlistsLoaded: false
    property bool playlistsLive: false
    property bool needsAuth: false
    property var searchResults: []
    property string searchQuery: ""
    property bool busy: false
    property string statusMsg: ""
    property int tickCounter: 0

    readonly property var eqPresets: ["Flat", "Jazz", "Rock", "Pop", "Classical", "Electronic"]
    readonly property string ctlScript: Quickshell.env("HOME") + "/.config/personal_scripts/music-ctl.py"

    function formatDur(secs) {
        var s = Math.max(0, Math.floor(secs || 0));
        var m = Math.floor(s / 60);
        var r = s % 60;
        return m + ":" + (r < 10 ? "0" : "") + r;
    }

    function toggle() {
        if (mp.open) {
            mp.close();
            return;
        }
        mp.open = true;
        mp.statusMsg = "";
        mp.ensureAndRefresh();
    }

    function close() {
        mp.open = false;
    }

    function ensureAndRefresh() {
        if (!ensureProc.running) {
            ensureProc.command = [mp.ctlScript, "ensure"];
            ensureProc.running = true;
        }
    }

    function refreshStatus() {
        if (statusProc.running) return;
        statusProc.command = [mp.ctlScript, "status"];
        statusProc.running = true;
    }

    function refreshPlaylists() {
        if (playlistProc.running) return;
        playlistProc.command = [mp.ctlScript, "playlists"];
        playlistProc.running = true;
    }

    function runAction(args, msg) {
        if (msg) {
            mp.busy = true;
            mp.statusMsg = msg;
        }
        actionProc.command = [mp.ctlScript].concat(args);
        actionProc.running = true;
    }

    function runSearch(q) {
        var trimmed = (q || "").trim();
        mp.searchQuery = trimmed;
        if (trimmed === "") {
            mp.searchResults = [];
            return;
        }
        mp.busy = true;
        mp.statusMsg = "Searching…";
        searchProc.command = [mp.ctlScript, "search", trimmed];
        searchProc.running = true;
    }

    function cycleEq() {
        var idx = mp.eqPresets.indexOf(mp.eqPreset);
        var next = mp.eqPresets[(idx + 1) % mp.eqPresets.length];
        mp.eqPreset = next;
        mp.runAction(["eq", next], "");
    }

    function openTuiForAuth() {
        mp.close();
        tuiProc.command = ["sh", "-c", "pkill -x cliamp >/dev/null 2>&1 || true; sleep 0.15; setsid -f kitty --class floating-kitty -e cliamp >/dev/null 2>&1"];
        tuiProc.running = true;
    }

    Process {
        id: ensureProc
        running: false
        onExited: {
            mp.refreshStatus();
            if (!mp.playlistsLoaded)
                mp.refreshPlaylists();
        }
    }

    Process {
        id: statusProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = text.trim();
                if (!raw) return;
                try {
                    var d = JSON.parse(raw);
                    mp.daemonRunning = !!d.daemon;
                    mp.playState = d.state || "stopped";
                    mp.currentTrack = d.track || null;
                    mp.positionSecs = d.position || 0;
                    mp.durationSecs = d.duration || 0;
                    mp.seekable = !!d.seekable;
                    mp.currentIndex = (d.index !== undefined) ? d.index : -1;
                    mp.shuffleOn = !!d.shuffle;
                    mp.repeatMode = d.repeat || "Off";
                    mp.volumeDb = (d.volume !== undefined) ? d.volume : 0.0;
                    mp.eqPreset = d.eq_preset || "Flat";
                    mp.queueItems = d.queue || [];
                } catch (e) {}
            }
        }
    }

    Process {
        id: playlistProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = text.trim();
                if (!raw) return;
                try {
                    var d = JSON.parse(raw);
                    mp.playlists = d.playlists || [];
                    mp.playlistsLive = !!d.live;
                    mp.needsAuth = !!d.needs_auth;
                    mp.playlistsLoaded = true;
                } catch (e) {}
            }
        }
    }

    Process {
        id: searchProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                mp.busy = false;
                mp.statusMsg = "";
                var raw = text.trim();
                if (!raw) return;
                try {
                    var d = JSON.parse(raw);
                    mp.searchResults = d.results || [];
                    if (!d.ok && d.error)
                        mp.statusMsg = d.error;
                } catch (e) {}
            }
        }
    }

    Process {
        id: actionProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                mp.busy = false;
                mp.statusMsg = "";
                var raw = text.trim();
                if (raw) {
                    try {
                        var d = JSON.parse(raw);
                        if (d.ok === false && d.error)
                            mp.statusMsg = d.error;
                    } catch (e) {}
                }
                mp.refreshStatus();
            }
        }
    }

    Process {
        id: tuiProc
        running: false
    }

    // Smooth 1s progress ticker ONLY while panel is open & playing (0 idle CPU)
    Timer {
        interval: 1000
        running: mp.open && mp.daemonRunning
        repeat: true
        onTriggered: {
            if (mp.playState === "playing" && mp.durationSecs > 0) {
                mp.positionSecs = Math.min(mp.durationSecs, mp.positionSecs + 1);
            }
            mp.tickCounter++;
            if (mp.tickCounter % 4 === 0)
                mp.refreshStatus();
        }
    }

    // =====================================================================
    // LAZY-LOADED FLOATING MUSIC CENTER (0 KB RAM WHEN CLOSED)
    // =====================================================================
    LazyLoader {
        active: mp.open

        PanelWindow {
            id: musicWin
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-music"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            // Click outside card to dismiss
            Rectangle {
                anchors.fill: parent
                color: "#2E000000"

                MouseArea {
                    anchors.fill: parent
                    onClicked: mp.close()
                }
            }

            // Main Music Center Card
            Rectangle {
                id: card
                anchors.top: parent.top
                anchors.topMargin: mp.topMargin + 8
                anchors.horizontalCenter: parent.horizontalCenter
                width: 520
                height: 590
                radius: 16
                color: mp.surfaceBg
                border.width: 1
                border.color: mp.borderColor
                focus: true

                Keys.onEscapePressed: mp.close()

                // Swallow background clicks
                MouseArea {
                    anchors.fill: parent
                    z: -1
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 14

                    // ── HEADER ──
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: "Music"
                            color: mp.fgMain
                            font.family: mp.uiFont
                            font.pixelSize: 16
                            font.bold: true
                        }

                        Text {
                            text: mp.statusMsg !== ""
                                ? mp.statusMsg
                                : (mp.daemonRunning
                                    ? (mp.playState === "playing" ? "Playing" : (mp.playState === "paused" ? "Paused" : "Ready"))
                                    : "Stopped")
                            color: mp.fgMuted
                            font.family: mp.uiFont
                            font.pixelSize: 12
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        // Launch cliamp TUI (for OAuth / full terminal view)
                        Rectangle {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 28
                            radius: 8
                            color: tuiBtnMa.containsMouse ? mp.cardHoverBg : mp.cardBg

                            Text {
                                anchors.centerIn: parent
                                text: "󰆍"
                                color: tuiBtnMa.containsMouse ? mp.fgMain : mp.fgMuted
                                font.family: mp.monoFont
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: tuiBtnMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mp.openTuiForAuth()
                            }
                        }

                        // Toggle headless cliamp daemon on/off
                        Rectangle {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 28
                            radius: 8
                            color: pwrBtnMa.containsMouse ? mp.cardHoverBg : mp.cardBg

                            Text {
                                anchors.centerIn: parent
                                text: "⏻"
                                color: mp.daemonRunning ? mp.uiAccent : mp.fgMuted
                                font.family: mp.monoFont
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: pwrBtnMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (mp.daemonRunning) {
                                        mp.daemonRunning = false;
                                        mp.playState = "stopped";
                                        mp.currentTrack = null;
                                        mp.queueItems = [];
                                        mp.runAction(["stop-daemon"], "");
                                    } else {
                                        mp.runAction(["ensure"], "Starting…");
                                    }
                                }
                            }
                        }

                        // Close
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 8
                            color: closeMa.containsMouse ? mp.cardHoverBg : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                color: closeMa.containsMouse ? mp.fgMain : mp.fgMuted
                                font.family: mp.uiFont
                                font.pixelSize: 12
                            }

                            MouseArea {
                                id: closeMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mp.close()
                            }
                        }
                    }

                    // ── NOW PLAYING HERO CARD ──
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 174
                        radius: 12
                        color: mp.cardBg
                        border.width: 1
                        border.color: mp.isKintsugi ? "#22d4b16a" : "#12FFFFFF"

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 11

                            // Art + Title/Artist
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 14

                                Rectangle {
                                    Layout.preferredWidth: 58
                                    Layout.preferredHeight: 58
                                    radius: 10
                                    color: mp.isKintsugi ? "#1F1B14" : "#18181D"
                                    clip: true

                                    Text {
                                        anchors.centerIn: parent
                                        visible: !artImg.visible
                                        text: "♪"
                                        color: mp.fgMuted
                                        font.family: mp.monoFont
                                        font.pixelSize: 22
                                    }

                                    Image {
                                        id: artImg
                                        anchors.fill: parent
                                        source: (mp.currentTrack && mp.currentTrack.art) ? mp.currentTrack.art : ""
                                        visible: source !== "" && status === Image.Ready
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        cache: false
                                        smooth: true
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4

                                    Text {
                                        Layout.fillWidth: true
                                        text: mp.currentTrack ? mp.currentTrack.title : "Nothing playing"
                                        color: mp.fgMain
                                        font.family: mp.uiFont
                                        font.pixelSize: 15
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: (mp.currentTrack && mp.currentTrack.artist)
                                            ? mp.currentTrack.artist
                                            : "Pick a playlist or search YouTube Music below"
                                        color: mp.fgMuted
                                        font.family: mp.uiFont
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            // Interactive Seek Bar
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Text {
                                    text: mp.formatDur(mp.positionSecs)
                                    color: mp.fgMuted
                                    font.family: mp.monoFont
                                    font.pixelSize: 11
                                    Layout.preferredWidth: 34
                                }

                                Item {
                                    id: seekTrack
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 16

                                    readonly property real frac: (mp.durationSecs > 0)
                                        ? Math.max(0.0, Math.min(1.0, mp.positionSecs / mp.durationSecs))
                                        : 0.0

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 4
                                        radius: 2
                                        color: "#1FFFFFFF"

                                        Rectangle {
                                            width: Math.round(parent.width * seekTrack.frac)
                                            height: parent.height
                                            radius: 2
                                            color: mp.uiAccent
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: mp.durationSecs > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: function(ev) {
                                            if (mp.durationSecs <= 0) return;
                                            var ratio = Math.max(0.0, Math.min(1.0, ev.x / width));
                                            var target = Math.round(ratio * mp.durationSecs);
                                            mp.positionSecs = target;
                                            mp.runAction(["seek", String(target)], "");
                                        }
                                    }
                                }

                                Text {
                                    text: mp.formatDur(mp.durationSecs)
                                    color: mp.fgMuted
                                    font.family: mp.monoFont
                                    font.pixelSize: 11
                                    Layout.preferredWidth: 34
                                    horizontalAlignment: Text.AlignRight
                                }
                            }

                            // Transport + Volume + EQ
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                // Shuffle
                                Rectangle {
                                    Layout.preferredWidth: 30
                                    Layout.preferredHeight: 30
                                    radius: 8
                                    color: mp.shuffleOn ? mp.cardHoverBg : (shufMa.containsMouse ? mp.cardBg : "transparent")

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰒟"
                                        color: mp.shuffleOn ? mp.uiAccent : mp.fgMuted
                                        font.family: mp.monoFont
                                        font.pixelSize: 14
                                    }

                                    MouseArea {
                                        id: shufMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mp.runAction(["shuffle"], "")
                                    }
                                }

                                // Previous
                                Rectangle {
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: 9
                                    color: prevMa.containsMouse ? mp.cardHoverBg : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰒮"
                                        color: mp.fgMain
                                        font.family: mp.monoFont
                                        font.pixelSize: 15
                                    }

                                    MouseArea {
                                        id: prevMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mp.runAction(["prev"], "")
                                    }
                                }

                                // Play / Pause
                                Rectangle {
                                    Layout.preferredWidth: 38
                                    Layout.preferredHeight: 34
                                    radius: 17
                                    color: mp.uiAccent
                                    opacity: playMa.containsMouse ? 0.88 : 1.0

                                    Text {
                                        anchors.centerIn: parent
                                        text: mp.playState === "playing" ? "󰏤" : "󰐊"
                                        color: mp.uiAccentFg
                                        font.family: mp.monoFont
                                        font.pixelSize: 16
                                    }

                                    MouseArea {
                                        id: playMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mp.runAction(["toggle"], "")
                                    }
                                }

                                // Next
                                Rectangle {
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: 9
                                    color: nextMa.containsMouse ? mp.cardHoverBg : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰒭"
                                        color: mp.fgMain
                                        font.family: mp.monoFont
                                        font.pixelSize: 15
                                    }

                                    MouseArea {
                                        id: nextMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mp.runAction(["next"], "")
                                    }
                                }

                                // Repeat
                                Rectangle {
                                    Layout.preferredWidth: 30
                                    Layout.preferredHeight: 30
                                    radius: 8
                                    color: mp.repeatMode !== "Off" ? mp.cardHoverBg : (repMa.containsMouse ? mp.cardBg : "transparent")

                                    Text {
                                        anchors.centerIn: parent
                                        text: mp.repeatMode === "One" ? "󰑘" : "󰑖"
                                        color: mp.repeatMode !== "Off" ? mp.uiAccent : mp.fgMuted
                                        font.family: mp.monoFont
                                        font.pixelSize: 14
                                    }

                                    MouseArea {
                                        id: repMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mp.runAction(["repeat"], "")
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                // Daemon volume (-24..+6 dB)
                                Text {
                                    text: "󰕾"
                                    color: mp.fgMuted
                                    font.family: mp.monoFont
                                    font.pixelSize: 13
                                }

                                Item {
                                    id: volBar
                                    Layout.preferredWidth: 74
                                    Layout.preferredHeight: 16
                                    readonly property real norm: Math.max(0.0, Math.min(1.0, (mp.volumeDb + 24.0) / 30.0))

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 4
                                        radius: 2
                                        color: "#1FFFFFFF"

                                        Rectangle {
                                            width: Math.round(parent.width * volBar.norm)
                                            height: parent.height
                                            radius: 2
                                            color: mp.uiAccent
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: function(ev) {
                                            var r = Math.max(0.0, Math.min(1.0, ev.x / width));
                                            var db = Math.round((r * 30.0) - 24.0);
                                            mp.volumeDb = db;
                                            mp.runAction(["volume", String(db)], "");
                                        }
                                        onWheel: function(w) {
                                            var step = (w.angleDelta.y > 0) ? 2 : -2;
                                            var db = Math.max(-24, Math.min(6, Math.round(mp.volumeDb + step)));
                                            mp.volumeDb = db;
                                            mp.runAction(["volume", String(db)], "");
                                        }
                                    }
                                }

                                // EQ Preset Cycle Pill
                                Rectangle {
                                    Layout.preferredWidth: eqTxt.implicitWidth + 16
                                    Layout.preferredHeight: 26
                                    radius: 7
                                    color: eqMa.containsMouse ? mp.cardHoverBg : mp.cardBg

                                    Text {
                                        id: eqTxt
                                        anchors.centerIn: parent
                                        text: mp.eqPreset
                                        color: mp.fgMain
                                        font.family: mp.monoFont
                                        font.pixelSize: 11
                                    }

                                    MouseArea {
                                        id: eqMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mp.cycleEq()
                                    }
                                }
                            }
                        }
                    }

                    // ── TAB BAR ──
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: [
                                { idx: 0, label: "Queue" + (mp.queueItems.length > 0 ? " (" + mp.queueItems.length + ")" : "") },
                                { idx: 1, label: "Playlists" + (mp.playlists.length > 0 ? " (" + mp.playlists.length + ")" : "") },
                                { idx: 2, label: "Search" }
                            ]

                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool selected: mp.activeTab === modelData.idx
                                Layout.preferredWidth: tabTxt.implicitWidth + 24
                                Layout.preferredHeight: 30
                                radius: 9
                                color: selected ? mp.uiAccent : (tabMa.containsMouse ? mp.cardHoverBg : mp.cardBg)
                                Behavior on color { ColorAnimation { duration: 130 } }

                                Text {
                                    id: tabTxt
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: parent.selected ? mp.uiAccentFg : mp.fgMain
                                    font.family: mp.uiFont
                                    font.pixelSize: 12
                                    font.bold: parent.selected
                                }

                                MouseArea {
                                    id: tabMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        mp.activeTab = modelData.idx;
                                        if (modelData.idx === 1 && !mp.playlistsLoaded)
                                            mp.refreshPlaylists();
                                        if (modelData.idx === 2)
                                            searchInput.forceActiveFocus();
                                    }
                                }
                            }
                        }

                        Item { Layout.fillWidth: true }

                        // Clear queue button (only on Queue tab when non-empty)
                        Rectangle {
                            visible: mp.activeTab === 0 && mp.queueItems.length > 0
                            Layout.preferredWidth: clrTxt.implicitWidth + 16
                            Layout.preferredHeight: 28
                            radius: 8
                            color: clrMa.containsMouse ? mp.cardHoverBg : "transparent"

                            Text {
                                id: clrTxt
                                anchors.centerIn: parent
                                text: "Clear"
                                color: clrMa.containsMouse ? mp.fgMain : mp.fgMuted
                                font.family: mp.uiFont
                                font.pixelSize: 12
                            }

                            MouseArea {
                                id: clrMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mp.runAction(["queue-clear"], "")
                            }
                        }

                        // Refresh playlists button (only on Playlists tab)
                        Rectangle {
                            visible: mp.activeTab === 1
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 8
                            color: refMa.containsMouse ? mp.cardHoverBg : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "󰑐"
                                color: refMa.containsMouse ? mp.fgMain : mp.fgMuted
                                font.family: mp.monoFont
                                font.pixelSize: 14
                            }

                            MouseArea {
                                id: refMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mp.refreshPlaylists()
                            }
                        }
                    }

                    // ── TAB 0: QUEUE ──
                    Item {
                        visible: mp.activeTab === 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.centerIn: parent
                            visible: mp.queueItems.length === 0
                            text: "Queue is empty"
                            color: mp.fgMuted
                            font.family: mp.uiFont
                            font.pixelSize: 13
                        }

                        ListView {
                            anchors.fill: parent
                            clip: true
                            spacing: 4
                            model: mp.queueItems

                            delegate: Rectangle {
                                id: qRow
                                required property var modelData
                                readonly property bool isCur: modelData.index === mp.currentIndex
                                width: ListView.view.width
                                height: 46
                                radius: 9
                                color: isCur ? mp.cardHoverBg : (qMa.containsMouse ? mp.cardBg : "transparent")

                                MouseArea {
                                    id: qMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mp.runAction(["queue-play", String(modelData.index)], "")
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 10

                                    Text {
                                        text: qRow.isCur ? "♪" : String(modelData.index + 1)
                                        color: qRow.isCur ? mp.uiAccent : mp.fgMuted
                                        font.family: mp.monoFont
                                        font.pixelSize: 11
                                        Layout.preferredWidth: 20
                                        horizontalAlignment: Text.AlignHCenter
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.title
                                            color: qRow.isCur ? mp.uiAccent : mp.fgMain
                                            font.family: mp.uiFont
                                            font.pixelSize: 13
                                            font.bold: qRow.isCur
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            visible: modelData.artist !== ""
                                            text: modelData.artist
                                            color: mp.fgMuted
                                            font.family: mp.uiFont
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Text {
                                        visible: modelData.duration_secs > 0
                                        text: mp.formatDur(modelData.duration_secs)
                                        color: mp.fgMuted
                                        font.family: mp.monoFont
                                        font.pixelSize: 11
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: 24
                                        Layout.preferredHeight: 24
                                        radius: 6
                                        color: qRemMa.containsMouse ? "#28dc2626" : "transparent"
                                        opacity: (qMa.containsMouse || qRemMa.containsMouse) ? 1.0 : 0.0
                                        Behavior on opacity { NumberAnimation { duration: 120 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "✕"
                                            color: qRemMa.containsMouse ? "#ef4444" : mp.fgMuted
                                            font.family: mp.uiFont
                                            font.pixelSize: 11
                                        }

                                        MouseArea {
                                            id: qRemMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: mp.runAction(["queue-remove", String(modelData.index)], "")
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ── TAB 1: YOUTUBE MUSIC PLAYLISTS ──
                    ColumnLayout {
                        visible: mp.activeTab === 1
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 8

                        // Compact OAuth reconnect banner ONLY when Google token expired
                        Rectangle {
                            visible: mp.needsAuth
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            radius: 9
                            color: mp.cardBg
                            border.width: 1
                            border.color: mp.borderColor

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 8
                                spacing: 8

                                Text {
                                    Layout.fillWidth: true
                                    text: "Using cached playlists — Google token expired"
                                    color: mp.fgMuted
                                    font.family: mp.uiFont
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    Layout.preferredWidth: authTxt.implicitWidth + 16
                                    Layout.preferredHeight: 24
                                    radius: 6
                                    color: authMa.containsMouse ? mp.uiAccent : mp.cardHoverBg

                                    Text {
                                        id: authTxt
                                        anchors.centerIn: parent
                                        text: "Sign in"
                                        color: authMa.containsMouse ? mp.uiAccentFg : mp.fgMain
                                        font.family: mp.uiFont
                                        font.pixelSize: 11
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: authMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mp.openTuiForAuth()
                                    }
                                }
                            }
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Text {
                                anchors.centerIn: parent
                                visible: mp.playlists.length === 0
                                text: mp.playlistsLoaded ? "No playlists found" : "Loading playlists…"
                                color: mp.fgMuted
                                font.family: mp.uiFont
                                font.pixelSize: 13
                            }

                            ListView {
                                anchors.fill: parent
                                clip: true
                                spacing: 4
                                model: mp.playlists

                                delegate: Rectangle {
                                    required property var modelData
                                    width: ListView.view.width
                                    height: 44
                                    radius: 9
                                    color: plMa.containsMouse ? mp.cardBg : "transparent"

                                    MouseArea {
                                        id: plMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            mp.activeTab = 0;
                                            mp.runAction(["load-playlist", modelData.id], "Loading " + modelData.name + "…");
                                        }
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        spacing: 10

                                        Text {
                                            text: "󰲸"
                                            color: plMa.containsMouse ? mp.uiAccent : mp.fgMuted
                                            font.family: mp.monoFont
                                            font.pixelSize: 14
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            color: mp.fgMain
                                            font.family: mp.uiFont
                                            font.pixelSize: 13
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            visible: modelData.track_count > 0
                                            text: modelData.track_count + " tracks"
                                            color: mp.fgMuted
                                            font.family: mp.monoFont
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ── TAB 2: YOUTUBE MUSIC SEARCH ──
                    ColumnLayout {
                        visible: mp.activeTab === 2
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 10

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 38
                            radius: 10
                            color: mp.cardBg
                            border.width: 1
                            border.color: searchInput.activeFocus ? mp.uiAccent : mp.borderColor

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 10
                                spacing: 8

                                Text {
                                    text: "󰍉"
                                    color: mp.fgMuted
                                    font.family: mp.monoFont
                                    font.pixelSize: 14
                                }

                                TextInput {
                                    id: searchInput
                                    Layout.fillWidth: true
                                    color: mp.fgMain
                                    font.family: mp.uiFont
                                    font.pixelSize: 13
                                    clip: true
                                    selectByMouse: true
                                    onAccepted: mp.runSearch(text)

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: searchInput.text === ""
                                        text: "Search songs, artists, albums…"
                                        color: mp.fgMuted
                                        font.family: mp.uiFont
                                        font.pixelSize: 13
                                    }
                                }
                            }
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Text {
                                anchors.centerIn: parent
                                visible: mp.searchResults.length === 0 && !mp.busy
                                text: mp.searchQuery === "" ? "Type a song or artist and press Enter" : "No results"
                                color: mp.fgMuted
                                font.family: mp.uiFont
                                font.pixelSize: 13
                            }

                            ListView {
                                anchors.fill: parent
                                clip: true
                                spacing: 4
                                model: mp.searchResults

                                delegate: Rectangle {
                                    required property var modelData
                                    width: ListView.view.width
                                    height: 52
                                    radius: 9
                                    color: resMa.containsMouse ? mp.cardBg : "transparent"

                                    MouseArea {
                                        id: resMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            mp.runAction([
                                                "play-url",
                                                modelData.path,
                                                modelData.title,
                                                modelData.artist,
                                                String(modelData.duration_secs)
                                            ], "Playing…");
                                        }
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        spacing: 10

                                        Rectangle {
                                            Layout.preferredWidth: 36
                                            Layout.preferredHeight: 36
                                            radius: 6
                                            color: "#18181D"
                                            clip: true

                                            Image {
                                                anchors.fill: parent
                                                source: modelData.art || ""
                                                fillMode: Image.PreserveAspectCrop
                                                asynchronous: true
                                                cache: false
                                                smooth: true
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2

                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.title
                                                color: mp.fgMain
                                                font.family: mp.uiFont
                                                font.pixelSize: 13
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.artist + (modelData.duration_secs > 0 ? " · " + mp.formatDur(modelData.duration_secs) : "")
                                                color: mp.fgMuted
                                                font.family: mp.uiFont
                                                font.pixelSize: 11
                                                elide: Text.ElideRight
                                            }
                                        }

                                        // Add to queue button
                                        Rectangle {
                                            Layout.preferredWidth: 28
                                            Layout.preferredHeight: 28
                                            radius: 7
                                            color: addQMa.containsMouse ? mp.uiAccent : mp.cardBg
                                            opacity: (resMa.containsMouse || addQMa.containsMouse) ? 1.0 : 0.45
                                            Behavior on opacity { NumberAnimation { duration: 120 } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "+"
                                                color: addQMa.containsMouse ? mp.uiAccentFg : mp.fgMain
                                                font.family: mp.monoFont
                                                font.pixelSize: 14
                                                font.bold: true
                                            }

                                            MouseArea {
                                                id: addQMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    mp.runAction([
                                                        "queue-url",
                                                        modelData.path,
                                                        modelData.title,
                                                        modelData.artist,
                                                        String(modelData.duration_secs)
                                                    ], "Queued");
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
    }
}
