import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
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
    readonly property color surfaceBg: isKintsugi ? "#F20B0A08" : "#F20A0A0D"
    readonly property color panelTint: isKintsugi ? "#10d4b16a" : "#08FFFFFF"
    readonly property color hoverBg: isKintsugi ? "#1Ad4b16a" : "#12FFFFFF"
    readonly property color activeBg: isKintsugi ? "#24d4b16a" : "#18FFFFFF"
    readonly property color hairline: isKintsugi ? "#1Fd4b16a" : "#14FFFFFF"
    readonly property color fgMain: isKintsugi ? "#f3ece0" : "#f4f4f6"
    readonly property color fgMuted: isKintsugi ? "#968c7c" : "#82828a"
    readonly property color fgDim: isKintsugi ? "#61594d" : "#52525b"
    readonly property string uiFont: "Inter"
    readonly property string monoFont: "JetBrainsMono Nerd Font"

    property bool open: false
    property string viewMode: "library" // "library" | "playlist" | "queue" | "search"
    property int selectedIdx: 0
    property int savedLibIdx: 0
    property real lastGTime: 0

    // Playback state
    property bool daemonRunning: false
    property string playState: "stopped"
    property var currentTrack: null
    property real positionSecs: 0
    property real durationSecs: 0
    property bool scrubbing: false
    property real scrubSecs: 0
    property int currentIndex: -1
    property bool shuffleOn: false
    property string repeatMode: "Off"
    property real volumeDb: 0.0
    property bool volDragging: false
    property var queueItems: []

    // Library & Search state
    property var playlists: []
    property bool playlistsLoaded: false
    property var openedPlaylist: null // {id, name, track_count}
    property var playlistTracks: []
    property int playlistTotal: 0
    property bool loadingTracks: false
    property var searchResults: []
    property string searchQuery: ""
    property bool searching: false
    property string loadingHint: ""
    property int tickCounter: 0

    readonly property var filteredPlaylistTracks: {
        var q = mp.searchQuery.trim().toLowerCase();
        if (q === "") return mp.playlistTracks;
        var out = [];
        for (var i = 0; i < mp.playlistTracks.length; i++) {
            var t = mp.playlistTracks[i];
            if ((t.title && t.title.toLowerCase().indexOf(q) !== -1) ||
                (t.artist && t.artist.toLowerCase().indexOf(q) !== -1)) {
                out.push(t);
            }
        }
        return out;
    }

    readonly property var filteredPlaylists: {
        var q = mp.searchQuery.trim().toLowerCase();
        if (q === "") return mp.playlists;
        var out = [];
        for (var i = 0; i < mp.playlists.length; i++) {
            var p = mp.playlists[i];
            if (p.name && p.name.toLowerCase().indexOf(q) !== -1)
                out.push(p);
        }
        return out;
    }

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
        mp.loadingHint = "";
        mp.clampSelection();
        mp.ensureAndRefresh();
    }

    function activeListCount() {
        if (mp.viewMode === "library") return mp.filteredPlaylists.length;
        if (mp.viewMode === "playlist") return mp.filteredPlaylistTracks.length;
        if (mp.viewMode === "queue") return mp.queueItems.length;
        if (mp.viewMode === "search") return mp.searchResults.length;
        return 0;
    }

    function clampSelection() {
        var n = mp.activeListCount();
        if (n <= 0) mp.selectedIdx = 0;
        else if (mp.selectedIdx >= n) mp.selectedIdx = n - 1;
        else if (mp.selectedIdx < 0) mp.selectedIdx = 0;
    }

    function moveSelection(delta) {
        var n = mp.activeListCount();
        if (n <= 0) {
            mp.selectedIdx = 0;
            return;
        }
        mp.selectedIdx = Math.max(0, Math.min(n - 1, mp.selectedIdx + delta));
    }

    function jumpSelection(idx) {
        var n = mp.activeListCount();
        if (n <= 0) {
            mp.selectedIdx = 0;
            return;
        }
        mp.selectedIdx = Math.max(0, Math.min(n - 1, idx));
    }

    function activateSelected() {
        var idx = mp.selectedIdx;
        if (mp.viewMode === "library") {
            if (idx >= 0 && idx < mp.filteredPlaylists.length) {
                mp.savedLibIdx = idx;
                mp.openPlaylist(mp.filteredPlaylists[idx]);
            }
        } else if (mp.viewMode === "playlist") {
            if (mp.openedPlaylist && idx >= 0 && idx < mp.filteredPlaylistTracks.length) {
                var tr = mp.filteredPlaylistTracks[idx];
                mp.previewTrack(tr);
                mp.runAction(["play-playlist-track", mp.openedPlaylist.id, String(tr.index)], "Loading stream…");
            }
        } else if (mp.viewMode === "queue") {
            if (idx >= 0 && idx < mp.queueItems.length) {
                var qt = mp.queueItems[idx];
                mp.previewTrack(qt);
                mp.runAction(["queue-play", String(qt.index)], "Loading stream…");
            }
        } else if (mp.viewMode === "search") {
            if (idx >= 0 && idx < mp.searchResults.length) {
                var sr = mp.searchResults[idx];
                mp.previewTrack(sr);
                mp.runAction(["play-url", sr.path, sr.title, sr.artist, String(sr.duration_secs)], "Loading stream…");
            }
        }
    }

    function queueSelected() {
        var idx = mp.selectedIdx;
        var item = null;
        if (mp.viewMode === "playlist" && idx >= 0 && idx < mp.filteredPlaylistTracks.length)
            item = mp.filteredPlaylistTracks[idx];
        else if (mp.viewMode === "search" && idx >= 0 && idx < mp.searchResults.length)
            item = mp.searchResults[idx];
        if (!item) return;
        mp.runAction(["queue-url", item.path, item.title, item.artist, String(item.duration_secs)], "Queued " + item.title);
    }

    function removeSelected() {
        if (mp.viewMode !== "queue") return;
        var idx = mp.selectedIdx;
        if (idx >= 0 && idx < mp.queueItems.length) {
            mp.runAction(["queue-remove", String(mp.queueItems[idx].index)], "");
            if (idx > 0 && idx >= mp.queueItems.length - 1)
                mp.selectedIdx = idx - 1;
        }
    }

    function playAllSelected() {
        if (mp.viewMode === "playlist" && mp.openedPlaylist) {
            mp.runAction(["load-playlist", mp.openedPlaylist.id], "Loading " + mp.openedPlaylist.name + "…");
        } else if (mp.viewMode === "library") {
            var idx = mp.selectedIdx;
            if (idx >= 0 && idx < mp.filteredPlaylists.length) {
                var pl = mp.filteredPlaylists[idx];
                mp.runAction(["load-playlist", pl.id], "Loading " + pl.name + "…");
            }
        }
    }

    function goBack() {
        if (mp.viewMode === "search") {
            mp.searchQuery = "";
            mp.viewMode = mp.openedPlaylist ? "playlist" : "library";
            mp.selectedIdx = mp.viewMode === "library" ? mp.savedLibIdx : 0;
            mp.clampSelection();
        } else if (mp.viewMode === "playlist") {
            mp.openedPlaylist = null;
            mp.searchQuery = "";
            mp.viewMode = "library";
            mp.selectedIdx = mp.savedLibIdx;
            mp.clampSelection();
        } else if (mp.viewMode === "queue") {
            mp.viewMode = "library";
            mp.selectedIdx = mp.savedLibIdx;
            mp.clampSelection();
        }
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

    function openPlaylist(pl) {
        mp.openedPlaylist = pl;
        mp.playlistTracks = [];
        mp.playlistTotal = pl.track_count || 0;
        mp.loadingTracks = true;
        mp.searchQuery = "";
        mp.selectedIdx = 0;
        mp.viewMode = "playlist";
        tracksProc.running = false;
        tracksProc.command = [mp.ctlScript, "playlist-tracks", pl.id, "2000"];
        tracksProc.running = true;
    }

    function runAction(args, hint) {
        if (hint !== undefined) mp.loadingHint = hint;
        actionProc.running = false;
        actionProc.command = [mp.ctlScript].concat(args);
        actionProc.running = true;
    }

    function previewTrack(item) {
        if (!item) return;
        mp.currentTrack = {
            title: item.title || "Loading…",
            artist: item.artist || "",
            path: item.path || "",
            duration_secs: item.duration_secs || 0,
            art: item.art || ""
        };
        mp.positionSecs = 0;
        mp.durationSecs = item.duration_secs || 0;
    }

    function runSearch(q) {
        var trimmed = (q || "").trim();
        mp.searchQuery = trimmed;
        if (trimmed === "") {
            mp.searchResults = [];
            mp.viewMode = mp.openedPlaylist ? "playlist" : "library";
            mp.clampSelection();
            return;
        }
        mp.viewMode = "search";
        mp.selectedIdx = 0;
        mp.searching = true;
        mp.searchResults = [];
        searchProc.running = false;
        searchProc.command = [mp.ctlScript, "search", trimmed];
        searchProc.running = true;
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
                    if (d.busy) return;
                    mp.daemonRunning = !!d.daemon;
                    mp.playState = d.state || "stopped";
                    if (d.track || !actionProc.running)
                        mp.currentTrack = d.track || null;
                    if (!mp.scrubbing)
                        mp.positionSecs = d.position || 0;
                    mp.durationSecs = d.duration || 0;
                    mp.currentIndex = (d.index !== undefined) ? d.index : -1;
                    mp.shuffleOn = !!d.shuffle;
                    mp.repeatMode = d.repeat || "Off";
                    if (!mp.volDragging)
                        mp.volumeDb = (d.volume !== undefined) ? d.volume : 0.0;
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
                    mp.playlistsLoaded = true;
                } catch (e) {}
            }
        }
    }

    Process {
        id: tracksProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                mp.loadingTracks = false;
                var raw = text.trim();
                if (!raw) return;
                try {
                    var d = JSON.parse(raw);
                    mp.playlistTracks = d.tracks || [];
                    mp.playlistTotal = d.total || mp.playlistTracks.length;
                } catch (e) {}
            }
        }
    }

    Process {
        id: searchProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                mp.searching = false;
                var raw = text.trim();
                if (!raw) return;
                try {
                    var d = JSON.parse(raw);
                    mp.searchResults = d.results || [];
                } catch (e) {}
            }
        }
    }

    Process {
        id: actionProc
        running: false
        onExited: {
            mp.loadingHint = "";
            mp.refreshStatus();
        }
    }

    Timer {
        interval: 1000
        running: mp.open && mp.daemonRunning
        repeat: true
        onTriggered: {
            if (!mp.scrubbing && mp.playState === "playing" && mp.durationSecs > 0) {
                mp.positionSecs = Math.min(mp.durationSecs, mp.positionSecs + 1);
            }
            mp.tickCounter++;
            if (mp.tickCounter % 4 === 0 && !actionProc.running)
                mp.refreshStatus();
        }
    }

    // =====================================================================
    // CLEAN 2-COLUMN FLOATING MUSIC PLAYER (0 KB RAM WHEN CLOSED)
    // =====================================================================
    LazyLoader {
        active: mp.open

        PanelWindow {
            id: musicWin
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-music"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            // Subtle backdrop click-to-dismiss
            Rectangle {
                anchors.fill: parent
                color: "#38000000"

                MouseArea {
                    anchors.fill: parent
                    onClicked: mp.close()
                }
            }

            Rectangle {
                id: card
                anchors.centerIn: parent
                width: 820
                height: 500
                radius: 18
                color: mp.surfaceBg
                border.width: 1
                border.color: mp.borderColor
                clip: true
                focus: true

                Component.onCompleted: card.forceActiveFocus()

                function activeListView() {
                    if (mp.viewMode === "library") return libList;
                    if (mp.viewMode === "playlist") return plTrackList;
                    if (mp.viewMode === "queue") return queueList;
                    if (mp.viewMode === "search") return searchList;
                    return null;
                }

                function ensureVisible() {
                    var lv = activeListView();
                    if (lv && mp.selectedIdx >= 0 && mp.selectedIdx < lv.count)
                        lv.positionViewAtIndex(mp.selectedIdx, ListView.Contain);
                }

                function jumpToTop() {
                    mp.jumpSelection(0);
                    var lv = activeListView();
                    if (lv && lv.count > 0) {
                        lv.positionViewAtBeginning();
                        Qt.callLater(function() {
                            if (lv) lv.positionViewAtIndex(0, ListView.Beginning);
                        });
                    }
                }

                function jumpToBottom() {
                    var last = mp.activeListCount() - 1;
                    mp.jumpSelection(last);
                    var lv = activeListView();
                    if (lv && lv.count > 0) {
                        lv.positionViewAtEnd();
                        Qt.callLater(function() {
                            if (lv && last >= 0) lv.positionViewAtIndex(last, ListView.End);
                        });
                    }
                }

                Keys.onPressed: function(ev) {
                    if (searchInput.activeFocus) return;

                    var ctrl = (ev.modifiers & Qt.ControlModifier) !== 0;
                    var shift = (ev.modifiers & Qt.ShiftModifier) !== 0;

                    if (ev.key === Qt.Key_Escape) {
                        if (searchInput.text !== "") {
                            searchInput.text = "";
                            mp.searchQuery = "";
                            if (mp.viewMode === "search") mp.goBack();
                            else mp.selectedIdx = 0;
                        } else if (mp.viewMode === "playlist" || mp.viewMode === "search") {
                            searchInput.text = "";
                            mp.goBack();
                        } else {
                            mp.close();
                        }
                        card.ensureVisible();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Q && !ctrl) {
                        mp.close();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Slash) {
                        searchInput.forceActiveFocus();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Space) {
                        mp.runAction(["toggle"], "");
                        ev.accepted = true;
                    } else if ((ev.key === Qt.Key_J && !ctrl) || ev.key === Qt.Key_Down) {
                        mp.moveSelection(1);
                        card.ensureVisible();
                        ev.accepted = true;
                    } else if ((ev.key === Qt.Key_K && !ctrl) || ev.key === Qt.Key_Up) {
                        mp.moveSelection(-1);
                        card.ensureVisible();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_D && ctrl) {
                        mp.moveSelection(6);
                        card.ensureVisible();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_U && ctrl) {
                        mp.moveSelection(-6);
                        card.ensureVisible();
                        ev.accepted = true;
                    } else if ((ev.key === Qt.Key_G && shift) || ev.text === "G") {
                        card.jumpToBottom();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_G && !shift && !ctrl) {
                        var now = Date.now();
                        if (now - mp.lastGTime < 420) {
                            card.jumpToTop();
                            mp.lastGTime = 0;
                        } else {
                            mp.lastGTime = now;
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_L || ev.key === Qt.Key_Right) {
                        mp.activateSelected();
                        card.ensureVisible();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_H || ev.key === Qt.Key_Left || ev.key === Qt.Key_Backspace) {
                        searchInput.text = "";
                        mp.goBack();
                        card.ensureVisible();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_P && shift) {
                        mp.playAllSelected();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_A && !ctrl) {
                        mp.queueSelected();
                        ev.accepted = true;
                    } else if ((ev.key === Qt.Key_D || ev.key === Qt.Key_X) && !ctrl) {
                        mp.removeSelected();
                        card.ensureVisible();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Tab || ev.key === Qt.Key_Backtab) {
                        if (mp.viewMode === "queue") {
                            mp.viewMode = mp.openedPlaylist ? "playlist" : "library";
                            mp.selectedIdx = mp.viewMode === "library" ? mp.savedLibIdx : 0;
                        } else {
                            if (mp.viewMode === "library") mp.savedLibIdx = mp.selectedIdx;
                            mp.viewMode = "queue";
                            mp.selectedIdx = (mp.currentIndex >= 0 && mp.currentIndex < mp.queueItems.length) ? mp.currentIndex : 0;
                        }
                        mp.clampSelection();
                        card.ensureVisible();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_1) {
                        mp.openedPlaylist = null;
                        searchInput.text = "";
                        mp.searchQuery = "";
                        mp.viewMode = "library";
                        mp.selectedIdx = mp.savedLibIdx;
                        mp.clampSelection();
                        card.ensureVisible();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_2) {
                        if (mp.viewMode === "library") mp.savedLibIdx = mp.selectedIdx;
                        mp.viewMode = "queue";
                        mp.selectedIdx = (mp.currentIndex >= 0 && mp.currentIndex < mp.queueItems.length) ? mp.currentIndex : 0;
                        mp.clampSelection();
                        card.ensureVisible();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_N && !ctrl) {
                        mp.runAction(["next"], "");
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_P && !shift && !ctrl) {
                        mp.runAction(["prev"], "");
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_BracketRight) {
                        if (mp.durationSecs > 0) {
                            var tFwd = Math.min(mp.durationSecs, Math.round(mp.positionSecs + 10));
                            mp.positionSecs = tFwd;
                            mp.runAction(["seek", String(tFwd)], "");
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_BracketLeft) {
                        if (mp.durationSecs > 0) {
                            var tBack = Math.max(0, Math.round(mp.positionSecs - 10));
                            mp.positionSecs = tBack;
                            mp.runAction(["seek", String(tBack)], "");
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Plus || ev.key === Qt.Key_Equal) {
                        var vUp = Math.min(0, Math.round(mp.volumeDb + 2));
                        mp.volumeDb = vUp;
                        mp.runAction(["volume", String(vUp)], "");
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Minus) {
                        var vDn = Math.max(-30, Math.round(mp.volumeDb - 2));
                        mp.volumeDb = vDn;
                        mp.runAction(["volume", String(vDn)], "");
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_S && !ctrl) {
                        mp.runAction(["shuffle"], "");
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_R && !ctrl) {
                        mp.runAction(["repeat"], "");
                        ev.accepted = true;
                    }
                }

                // Swallow clicks inside the card
                MouseArea {
                    anchors.fill: parent
                    z: -1
                }

                RowLayout {
                    anchors.fill: parent
                    spacing: 0

                    // =====================================================
                    // LEFT COLUMN: ALBUM ART + PLAYBACK CONTROLS
                    // =====================================================
                    Item {
                        Layout.preferredWidth: 300
                        Layout.fillHeight: true

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 24
                            spacing: 0

                            // Large square album art
                            ClippingRectangle {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 238
                                Layout.preferredHeight: 238
                                radius: 14
                                color: mp.isKintsugi ? "#17140F" : "#141418"
                                border.width: 1
                                border.color: mp.hairline

                                Text {
                                    anchors.centerIn: parent
                                    visible: heroArt.status !== Image.Ready
                                    text: "♪"
                                    color: mp.fgDim
                                    font.family: mp.monoFont
                                    font.pixelSize: 44
                                }

                                Image {
                                    id: heroArt
                                    anchors.fill: parent
                                    source: (mp.currentTrack && mp.currentTrack.art) ? mp.currentTrack.art : ""
                                    opacity: status === Image.Ready ? 1.0 : 0.0
                                    fillMode: Image.PreserveAspectCrop
                                    scale: (source.toString().indexOf("i.ytimg.com") !== -1) ? 1.34 : 1.0
                                    sourceSize.width: 320
                                    sourceSize.height: 240
                                    asynchronous: true
                                    cache: false
                                    smooth: true
                                }
                            }

                            Item { Layout.preferredHeight: 18 }

                            // Track Title & Artist
                            Text {
                                Layout.fillWidth: true
                                text: mp.currentTrack ? mp.currentTrack.title : (mp.loadingHint !== "" ? mp.loadingHint : "Not Playing")
                                color: mp.currentTrack || mp.loadingHint !== "" ? mp.fgMain : mp.fgMuted
                                font.family: mp.uiFont
                                font.pixelSize: 15
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Item { Layout.preferredHeight: 3 }

                            Text {
                                Layout.fillWidth: true
                                text: mp.loadingHint !== ""
                                    ? mp.loadingHint
                                    : ((mp.currentTrack && mp.currentTrack.artist) ? mp.currentTrack.artist : "YouTube Music")
                                color: mp.fgMuted
                                font.family: mp.uiFont
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }

                            Item { Layout.preferredHeight: 16 }

                            // Draggable Scrub Bar
                            Item {
                                id: scrubArea
                                Layout.fillWidth: true
                                Layout.preferredHeight: 18

                                readonly property real shownPos: mp.scrubbing ? mp.scrubSecs : mp.positionSecs
                                readonly property real frac: (mp.durationSecs > 0)
                                    ? Math.max(0.0, Math.min(1.0, shownPos / mp.durationSecs))
                                    : 0.0

                                Rectangle {
                                    id: scrubTrack
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    height: (scrubMa.containsMouse || mp.scrubbing) ? 6 : 4
                                    radius: 3
                                    color: "#1EFFFFFF"
                                    Behavior on height { NumberAnimation { duration: 100 } }

                                    Rectangle {
                                        width: Math.round(parent.width * scrubArea.frac)
                                        height: parent.height
                                        radius: 3
                                        color: mp.uiAccent
                                    }
                                }

                                Rectangle {
                                    visible: mp.durationSecs > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * scrubArea.frac) - 6))
                                    width: 12
                                    height: 12
                                    radius: 6
                                    color: mp.uiAccent
                                    opacity: (scrubMa.containsMouse || mp.scrubbing) ? 1.0 : 0.0
                                    Behavior on opacity { NumberAnimation { duration: 100 } }
                                }

                                MouseArea {
                                    id: scrubMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: mp.durationSecs > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onPressed: function(ev) {
                                        if (mp.durationSecs <= 0) return;
                                        mp.scrubbing = true;
                                        var r = Math.max(0.0, Math.min(1.0, ev.x / width));
                                        mp.scrubSecs = Math.round(r * mp.durationSecs);
                                    }
                                    onPositionChanged: function(ev) {
                                        if (!mp.scrubbing || mp.durationSecs <= 0) return;
                                        var r = Math.max(0.0, Math.min(1.0, ev.x / width));
                                        mp.scrubSecs = Math.round(r * mp.durationSecs);
                                    }
                                    onReleased: {
                                        if (!mp.scrubbing) return;
                                        var target = mp.scrubSecs;
                                        mp.positionSecs = target;
                                        mp.scrubbing = false;
                                        mp.runAction(["seek", String(target)], "");
                                    }
                                }
                            }

                            // Timestamps
                            RowLayout {
                                Layout.fillWidth: true

                                Text {
                                    text: mp.formatDur(scrubArea.shownPos)
                                    color: mp.fgDim
                                    font.family: mp.monoFont
                                    font.pixelSize: 11
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: mp.formatDur(mp.durationSecs)
                                    color: mp.fgDim
                                    font.family: mp.monoFont
                                    font.pixelSize: 11
                                }
                            }

                            Item { Layout.preferredHeight: 14 }

                            // Transport Row (Shuffle · Prev · Play/Pause · Next · Repeat)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: 16
                                    color: shufMa.containsMouse ? mp.hoverBg : "transparent"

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

                                Item { Layout.preferredWidth: 10 }

                                Rectangle {
                                    Layout.preferredWidth: 36
                                    Layout.preferredHeight: 36
                                    radius: 18
                                    color: prevMa.containsMouse ? mp.hoverBg : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰒮"
                                        color: mp.fgMain
                                        font.family: mp.monoFont
                                        font.pixelSize: 17
                                    }

                                    MouseArea {
                                        id: prevMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mp.runAction(["prev"], "")
                                    }
                                }

                                Item { Layout.preferredWidth: 12 }

                                Rectangle {
                                    Layout.preferredWidth: 44
                                    Layout.preferredHeight: 44
                                    radius: 22
                                    color: mp.uiAccent
                                    scale: playMa.pressed ? 0.94 : (playMa.containsMouse ? 1.04 : 1.0)
                                    Behavior on scale { NumberAnimation { duration: 100 } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: mp.playState === "playing" ? "󰏤" : "󰐊"
                                        color: mp.uiAccentFg
                                        font.family: mp.monoFont
                                        font.pixelSize: 19
                                    }

                                    MouseArea {
                                        id: playMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mp.runAction(["toggle"], "")
                                    }
                                }

                                Item { Layout.preferredWidth: 12 }

                                Rectangle {
                                    Layout.preferredWidth: 36
                                    Layout.preferredHeight: 36
                                    radius: 18
                                    color: nextMa.containsMouse ? mp.hoverBg : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰒭"
                                        color: mp.fgMain
                                        font.family: mp.monoFont
                                        font.pixelSize: 17
                                    }

                                    MouseArea {
                                        id: nextMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mp.runAction(["next"], "")
                                    }
                                }

                                Item { Layout.preferredWidth: 10 }

                                Rectangle {
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: 16
                                    color: repMa.containsMouse ? mp.hoverBg : "transparent"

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
                            }

                            Item { Layout.fillHeight: true }

                            // Full-width Draggable Volume Row (-30 dB .. 0 dB, 100% = unity 0 dB)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Text {
                                    text: mp.volumeDb <= -29 ? "󰝟" : (mp.volumeDb < -12 ? "󰖀" : "󰕾")
                                    color: mp.fgMuted
                                    font.family: mp.monoFont
                                    font.pixelSize: 14
                                }

                                Item {
                                    id: volArea
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 18
                                    readonly property real norm: Math.max(0.0, Math.min(1.0, (mp.volumeDb + 30.0) / 30.0))

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: (volMa.containsMouse || mp.volDragging) ? 5 : 4
                                        radius: 2
                                        color: "#1EFFFFFF"

                                        Rectangle {
                                            width: Math.round(parent.width * volArea.norm)
                                            height: parent.height
                                            radius: 2
                                            color: mp.fgMuted
                                        }
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * volArea.norm) - 5))
                                        width: 10
                                        height: 10
                                        radius: 5
                                        color: mp.uiAccent
                                        opacity: (volMa.containsMouse || mp.volDragging) ? 1.0 : 0.0
                                        Behavior on opacity { NumberAnimation { duration: 100 } }
                                    }

                                    MouseArea {
                                        id: volMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onPressed: function(ev) {
                                            mp.volDragging = true;
                                            var r = Math.max(0.0, Math.min(1.0, ev.x / width));
                                            mp.volumeDb = Math.round((r * 30.0) - 30.0);
                                        }
                                        onPositionChanged: function(ev) {
                                            if (!mp.volDragging) return;
                                            var r = Math.max(0.0, Math.min(1.0, ev.x / width));
                                            mp.volumeDb = Math.round((r * 30.0) - 30.0);
                                        }
                                        onReleased: {
                                            mp.volDragging = false;
                                            mp.runAction(["volume", String(Math.round(mp.volumeDb))], "");
                                        }
                                        onWheel: function(w) {
                                            var step = (w.angleDelta.y > 0) ? 2 : -2;
                                            var db = Math.max(-30, Math.min(0, Math.round(mp.volumeDb + step)));
                                            mp.volumeDb = db;
                                            mp.runAction(["volume", String(db)], "");
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Crisp 1px Vertical Divider
                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        color: mp.hairline
                    }

                    // =====================================================
                    // RIGHT COLUMN: ALWAYS-READY SEARCH + LIBRARY / QUEUE
                    // =====================================================
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 20
                            spacing: 14

                            // Top Bar: Search Input + Close
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 40
                                    radius: 10
                                    color: mp.panelTint
                                    border.width: 1
                                    border.color: searchInput.activeFocus ? mp.uiAccent : mp.hairline

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 10
                                        spacing: 8

                                        Text {
                                            text: "󰍉"
                                            color: searchInput.activeFocus ? mp.fgMain : mp.fgMuted
                                            font.family: mp.monoFont
                                            font.pixelSize: 15
                                        }

                                        TextInput {
                                            id: searchInput
                                            Layout.fillWidth: true
                                            color: mp.fgMain
                                            font.family: mp.uiFont
                                            font.pixelSize: 13
                                            clip: true
                                            selectByMouse: true
                                            onTextChanged: {
                                                mp.searchQuery = text;
                                                mp.selectedIdx = 0;
                                            }
                                            onAccepted: {
                                                mp.runSearch(text);
                                                card.forceActiveFocus();
                                            }
                                            Keys.onPressed: function(ev) {
                                                var ctrl = (ev.modifiers & Qt.ControlModifier) !== 0;
                                                if (ev.key === Qt.Key_Escape) {
                                                    card.forceActiveFocus();
                                                    ev.accepted = true;
                                                } else if (ev.key === Qt.Key_Down || (ctrl && (ev.key === Qt.Key_J || ev.key === Qt.Key_N))) {
                                                    mp.selectedIdx = 0;
                                                    card.forceActiveFocus();
                                                    card.ensureVisible();
                                                    ev.accepted = true;
                                                }
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: searchInput.text === ""
                                                text: mp.viewMode === "playlist" && mp.openedPlaylist
                                                    ? ("Filter " + mp.openedPlaylist.name + " or press Enter to search YouTube")
                                                    : "Search YouTube Music…"
                                                color: mp.fgMuted
                                                font.family: mp.uiFont
                                                font.pixelSize: 13
                                            }
                                        }

                                        Rectangle {
                                            visible: searchInput.text !== ""
                                            Layout.preferredWidth: 22
                                            Layout.preferredHeight: 22
                                            radius: 11
                                            color: clearSearchMa.containsMouse ? mp.hoverBg : "transparent"

                                            Text {
                                                anchors.centerIn: parent
                                                text: "✕"
                                                color: mp.fgMuted
                                                font.family: mp.uiFont
                                                font.pixelSize: 10
                                            }

                                            MouseArea {
                                                id: clearSearchMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    searchInput.text = "";
                                                    mp.searchQuery = "";
                                                    if (mp.viewMode === "search")
                                                        mp.viewMode = mp.openedPlaylist ? "playlist" : "library";
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 34
                                    Layout.preferredHeight: 34
                                    radius: 9
                                    color: closeMa.containsMouse ? mp.hoverBg : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: "✕"
                                        color: closeMa.containsMouse ? mp.fgMain : mp.fgMuted
                                        font.family: mp.uiFont
                                        font.pixelSize: 13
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

                            // Navigation Header (Clean Minimal Text Tabs OR Playlist Back Bar)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 18

                                // Back button when inside a playlist or search
                                Rectangle {
                                    visible: mp.viewMode === "playlist" || mp.viewMode === "search"
                                    Layout.preferredWidth: backRow.implicitWidth + 12
                                    Layout.preferredHeight: 28
                                    radius: 8
                                    color: backMa.containsMouse ? mp.hoverBg : "transparent"

                                    Row {
                                        id: backRow
                                        anchors.centerIn: parent
                                        spacing: 6

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "←"
                                            color: mp.fgMain
                                            font.family: mp.uiFont
                                            font.pixelSize: 14
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: mp.viewMode === "search"
                                                ? "Results"
                                                : (mp.openedPlaylist ? mp.openedPlaylist.name : "Library")
                                            color: mp.fgMain
                                            font.family: mp.uiFont
                                            font.pixelSize: 14
                                            font.bold: true
                                        }
                                    }

                                    MouseArea {
                                        id: backMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (mp.viewMode === "search") {
                                                searchInput.text = "";
                                                mp.searchQuery = "";
                                                mp.viewMode = mp.openedPlaylist ? "playlist" : "library";
                                            } else {
                                                mp.openedPlaylist = null;
                                                searchInput.text = "";
                                                mp.searchQuery = "";
                                                mp.viewMode = "library";
                                            }
                                        }
                                    }
                                }

                                // Top-level clean text tabs (Library · Queue)
                                Item {
                                    visible: mp.viewMode === "library" || mp.viewMode === "queue"
                                    Layout.preferredWidth: libTabTxt.implicitWidth
                                    Layout.preferredHeight: 28

                                    Text {
                                        id: libTabTxt
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Library"
                                        color: mp.viewMode === "library" ? mp.fgMain : mp.fgMuted
                                        font.family: mp.uiFont
                                        font.pixelSize: 14
                                        font.bold: mp.viewMode === "library"
                                    }

                                    Rectangle {
                                        visible: mp.viewMode === "library"
                                        anchors.bottom: parent.bottom
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 2
                                        radius: 1
                                        color: mp.uiAccent
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mp.viewMode = "library"
                                    }
                                }

                                Item {
                                    visible: mp.viewMode === "library" || mp.viewMode === "queue"
                                    Layout.preferredWidth: qTabTxt.implicitWidth
                                    Layout.preferredHeight: 28

                                    Text {
                                        id: qTabTxt
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: mp.queueItems.length > 0 ? ("Up Next · " + mp.queueItems.length) : "Up Next"
                                        color: mp.viewMode === "queue" ? mp.fgMain : mp.fgMuted
                                        font.family: mp.uiFont
                                        font.pixelSize: 14
                                        font.bold: mp.viewMode === "queue"
                                    }

                                    Rectangle {
                                        visible: mp.viewMode === "queue"
                                        anchors.bottom: parent.bottom
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 2
                                        radius: 1
                                        color: mp.uiAccent
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mp.viewMode = "queue"
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                // Play All button inside a playlist
                                Rectangle {
                                    visible: mp.viewMode === "playlist" && mp.openedPlaylist !== null
                                    Layout.preferredWidth: playAllTxt.implicitWidth + 20
                                    Layout.preferredHeight: 28
                                    radius: 14
                                    color: playAllMa.containsMouse ? mp.uiAccent : mp.hoverBg

                                    Text {
                                        id: playAllTxt
                                        anchors.centerIn: parent
                                        text: "Play all"
                                        color: playAllMa.containsMouse ? mp.uiAccentFg : mp.fgMain
                                        font.family: mp.uiFont
                                        font.pixelSize: 12
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: playAllMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mp.runAction(["load-playlist", mp.openedPlaylist.id], "Loading…")
                                    }
                                }

                                // Clear Queue action
                                Rectangle {
                                    visible: mp.viewMode === "queue" && mp.queueItems.length > 0
                                    Layout.preferredWidth: clrTxt.implicitWidth + 14
                                    Layout.preferredHeight: 26
                                    radius: 7
                                    color: clrMa.containsMouse ? mp.hoverBg : "transparent"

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
                            }

                            // =============================================
                            // CONTENT AREA
                            // =============================================
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                // ── VIEW 1: LIBRARY (PLAYLISTS) ──
                                ListView {
                                    id: libList
                                    visible: mp.viewMode === "library"
                                    anchors.fill: parent
                                    clip: true
                                    spacing: 4
                                    model: mp.filteredPlaylists

                                    delegate: Rectangle {
                                        required property var modelData
                                        required property int index
                                        readonly property bool isSel: mp.viewMode === "library" && index === mp.selectedIdx
                                        width: ListView.view.width
                                        height: 48
                                        radius: 10
                                        color: (isSel || plRowMa.containsMouse) ? mp.hoverBg : "transparent"

                                        Rectangle {
                                            visible: parent.isSel
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 2
                                            height: 20
                                            radius: 1
                                            color: mp.uiAccent
                                        }

                                        MouseArea {
                                            id: plRowMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                mp.savedLibIdx = index;
                                                mp.openPlaylist(modelData);
                                            }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 12

                                            Rectangle {
                                                Layout.preferredWidth: 34
                                                Layout.preferredHeight: 34
                                                radius: 8
                                                color: mp.panelTint

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: modelData.id === "LM" ? "♥" : "󰲸"
                                                    color: modelData.id === "LM" ? mp.uiAccent : mp.fgMuted
                                                    font.family: mp.monoFont
                                                    font.pixelSize: 14
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.name
                                                    color: mp.fgMain
                                                    font.family: mp.uiFont
                                                    font.pixelSize: 13
                                                    font.bold: modelData.id === "LM"
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    visible: modelData.track_count > 0 || modelData.id === "LM"
                                                    text: modelData.track_count > 0 ? (modelData.track_count + " songs") : "Your liked songs"
                                                    color: mp.fgMuted
                                                    font.family: mp.uiFont
                                                    font.pixelSize: 11
                                                }
                                            }

                                            // Quick-play playlist button on hover
                                            Rectangle {
                                                Layout.preferredWidth: 30
                                                Layout.preferredHeight: 30
                                                radius: 15
                                                color: plPlayMa.containsMouse ? mp.uiAccent : mp.activeBg
                                                opacity: (plRowMa.containsMouse || plPlayMa.containsMouse) ? 1.0 : 0.0
                                                Behavior on opacity { NumberAnimation { duration: 110 } }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "󰐊"
                                                    color: plPlayMa.containsMouse ? mp.uiAccentFg : mp.fgMain
                                                    font.family: mp.monoFont
                                                    font.pixelSize: 13
                                                }

                                                MouseArea {
                                                    id: plPlayMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: mp.runAction(["load-playlist", modelData.id], "Loading " + modelData.name + "…")
                                                }
                                            }
                                        }
                                    }
                                }

                                // ── VIEW 2: PLAYLIST TRACKS DRILL-DOWN ──
                                Text {
                                    anchors.centerIn: parent
                                    visible: mp.viewMode === "playlist" && mp.loadingTracks
                                    text: "Loading tracks…"
                                    color: mp.fgMuted
                                    font.family: mp.uiFont
                                    font.pixelSize: 13
                                }

                                ListView {
                                    id: plTrackList
                                    visible: mp.viewMode === "playlist" && !mp.loadingTracks
                                    anchors.fill: parent
                                    clip: true
                                    spacing: 3
                                    model: mp.filteredPlaylistTracks

                                    delegate: Rectangle {
                                        required property var modelData
                                        required property int index
                                        readonly property bool isSel: mp.viewMode === "playlist" && index === mp.selectedIdx
                                        width: ListView.view.width
                                        height: 52
                                        radius: 10
                                        color: (isSel || ptMa.containsMouse) ? mp.hoverBg : "transparent"

                                        Rectangle {
                                            visible: parent.isSel
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 2
                                            height: 22
                                            radius: 1
                                            color: mp.uiAccent
                                        }

                                        MouseArea {
                                            id: ptMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (mp.openedPlaylist) {
                                                    mp.previewTrack(modelData);
                                                    mp.runAction([
                                                        "play-playlist-track",
                                                        mp.openedPlaylist.id,
                                                        String(modelData.index)
                                                    ], "Loading stream…");
                                                }
                                            }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            spacing: 12

                                            Rectangle {
                                                Layout.preferredWidth: 38
                                                Layout.preferredHeight: 38
                                                radius: 7
                                                color: mp.panelTint
                                                clip: true

                                                Image {
                                                    anchors.fill: parent
                                                    source: modelData.art || ""
                                                    fillMode: Image.PreserveAspectCrop
                                                    sourceSize.width: 80
                                                    sourceSize.height: 80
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
                                                color: mp.fgDim
                                                font.family: mp.monoFont
                                                font.pixelSize: 11
                                            }

                                            Rectangle {
                                                Layout.preferredWidth: 26
                                                Layout.preferredHeight: 26
                                                radius: 13
                                                color: ptAddMa.containsMouse ? mp.uiAccent : mp.activeBg
                                                opacity: (ptMa.containsMouse || ptAddMa.containsMouse) ? 1.0 : 0.0
                                                Behavior on opacity { NumberAnimation { duration: 110 } }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "+"
                                                    color: ptAddMa.containsMouse ? mp.uiAccentFg : mp.fgMain
                                                    font.family: mp.monoFont
                                                    font.pixelSize: 14
                                                    font.bold: true
                                                }

                                                MouseArea {
                                                    id: ptAddMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: mp.runAction([
                                                        "queue-url",
                                                        modelData.path,
                                                        modelData.title,
                                                        modelData.artist,
                                                        String(modelData.duration_secs)
                                                    ], "")
                                                }
                                            }
                                        }
                                    }
                                }

                                // ── VIEW 3: UP NEXT QUEUE ──
                                Text {
                                    anchors.centerIn: parent
                                    visible: mp.viewMode === "queue" && mp.queueItems.length === 0
                                    text: "Nothing queued yet"
                                    color: mp.fgMuted
                                    font.family: mp.uiFont
                                    font.pixelSize: 13
                                }

                                ListView {
                                    id: queueList
                                    visible: mp.viewMode === "queue" && mp.queueItems.length > 0
                                    anchors.fill: parent
                                    clip: true
                                    spacing: 3
                                    model: mp.queueItems

                                    delegate: Rectangle {
                                        id: qRow
                                        required property var modelData
                                        required property int index
                                        readonly property bool isCur: modelData.index === mp.currentIndex
                                        readonly property bool isSel: mp.viewMode === "queue" && index === mp.selectedIdx
                                        width: ListView.view.width
                                        height: 50
                                        radius: 10
                                        color: isCur ? mp.activeBg : ((isSel || qMa.containsMouse) ? mp.hoverBg : "transparent")

                                        Rectangle {
                                            visible: qRow.isSel
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 2
                                            height: 22
                                            radius: 1
                                            color: mp.uiAccent
                                        }

                                        MouseArea {
                                            id: qMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                mp.previewTrack(modelData);
                                                mp.runAction(["queue-play", String(modelData.index)], "Loading stream…");
                                            }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            spacing: 12

                                            Rectangle {
                                                Layout.preferredWidth: 36
                                                Layout.preferredHeight: 36
                                                radius: 7
                                                color: mp.panelTint
                                                clip: true

                                                Image {
                                                    anchors.fill: parent
                                                    source: modelData.art || ""
                                                    fillMode: Image.PreserveAspectCrop
                                                    sourceSize.width: 80
                                                    sourceSize.height: 80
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
                                                color: mp.fgDim
                                                font.family: mp.monoFont
                                                font.pixelSize: 11
                                            }

                                            Rectangle {
                                                Layout.preferredWidth: 24
                                                Layout.preferredHeight: 24
                                                radius: 12
                                                color: qRemMa.containsMouse ? "#28dc2626" : "transparent"
                                                opacity: (qMa.containsMouse || qRemMa.containsMouse) ? 1.0 : 0.0
                                                Behavior on opacity { NumberAnimation { duration: 110 } }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "✕"
                                                    color: qRemMa.containsMouse ? "#ef4444" : mp.fgMuted
                                                    font.family: mp.uiFont
                                                    font.pixelSize: 10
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

                                // ── VIEW 4: YOUTUBE MUSIC SEARCH RESULTS ──
                                Text {
                                    anchors.centerIn: parent
                                    visible: mp.viewMode === "search" && (mp.searching || mp.searchResults.length === 0)
                                    text: mp.searching ? "Searching…" : "No results"
                                    color: mp.fgMuted
                                    font.family: mp.uiFont
                                    font.pixelSize: 13
                                }

                                ListView {
                                    id: searchList
                                    visible: mp.viewMode === "search" && !mp.searching && mp.searchResults.length > 0
                                    anchors.fill: parent
                                    clip: true
                                    spacing: 3
                                    model: mp.searchResults

                                    delegate: Rectangle {
                                        required property var modelData
                                        required property int index
                                        readonly property bool isSel: mp.viewMode === "search" && index === mp.selectedIdx
                                        width: ListView.view.width
                                        height: 52
                                        radius: 10
                                        color: (isSel || resMa.containsMouse) ? mp.hoverBg : "transparent"

                                        Rectangle {
                                            visible: parent.isSel
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 2
                                            height: 22
                                            radius: 1
                                            color: mp.uiAccent
                                        }

                                        MouseArea {
                                            id: resMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                mp.previewTrack(modelData);
                                                mp.runAction([
                                                    "play-url",
                                                    modelData.path,
                                                    modelData.title,
                                                    modelData.artist,
                                                    String(modelData.duration_secs)
                                                ], "Loading stream…");
                                            }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            spacing: 12

                                            Rectangle {
                                                Layout.preferredWidth: 38
                                                Layout.preferredHeight: 38
                                                radius: 7
                                                color: mp.panelTint
                                                clip: true

                                                Image {
                                                    anchors.fill: parent
                                                    source: modelData.art || ""
                                                    fillMode: Image.PreserveAspectCrop
                                                    sourceSize.width: 80
                                                    sourceSize.height: 80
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
                                                color: mp.fgDim
                                                font.family: mp.monoFont
                                                font.pixelSize: 11
                                            }

                                            Rectangle {
                                                Layout.preferredWidth: 26
                                                Layout.preferredHeight: 26
                                                radius: 13
                                                color: addQMa.containsMouse ? mp.uiAccent : mp.activeBg
                                                opacity: (resMa.containsMouse || addQMa.containsMouse) ? 1.0 : 0.0
                                                Behavior on opacity { NumberAnimation { duration: 110 } }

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
                                                    onClicked: mp.runAction([
                                                        "queue-url",
                                                        modelData.path,
                                                        modelData.title,
                                                        modelData.artist,
                                                        String(modelData.duration_secs)
                                                    ], "")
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
