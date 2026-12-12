import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

Item {
    id: ms

    property string themeId: "sumi-ink"
    property color accentColor: "#dc2626"
    property color accentAlt: "#991b1b"
    property color accentAura: "#38dc2626"
    property color fgOnAccent: "#ffffff"
    property color bgColor: "#E80A0A0D"
    property color borderColor: "#1FFFFFFF"
    property int panelRadius: 12

    signal toggleMusic()

    // Overlay visibility (LazyLoaded = 0 KB RAM & 0 processes when closed)
    property bool open: false
    property bool closing: false

    // Persistent preferences
    property string vizMode: "bars"          // "bars" | "wave" | "radial"
    property string colorSource: "theme"     // "theme" | "art"
    property string smoothPreset: "silky"    // "snappy" | "silky" | "dreamy"
    property real vizGain: 1.05              // 0.5 .. 2.0
    property int vizDensity: 48              // 32 | 48 | 64
    property bool vizMirrored: false
    property bool vizPeakCaps: true
    property int playerIndex: 0

    // On-demand drawer ("none" | "audio" | "tuning" | "shortcuts")
    property string activeDrawer: "none"

    // Lightweight caches
    property var lengthCache: ({})
    property int lengthCacheRev: 0
    property var artColorCache: ({})
    property bool prefsLoaded: false

    readonly property string uiFont: "Inter"
    readonly property string monoFont: "JetBrainsMono Nerd Font"
    readonly property bool isSumi: themeId === "sumi-ink"
    readonly property int cardRadius: isSumi ? 4 : Math.min(panelRadius + 6, 20)
    readonly property int artRadius: isSumi ? 3 : 12
    readonly property int btnRadius: isSumi ? 3 : 10

    readonly property color surfaceBase: {
        if (themeId === "sumi-ink") return "#F407070A";
        if (themeId === "kintsugi") return "#F40A0A10";
        if (themeId === "nordic") return "#F40D121A";
        if (themeId === "matcha") return "#F40E1410";
        if (themeId === "terracotta") return "#F4130E0B";
        if (themeId === "yozakura") return "#F40D0910";
        return "#F409090D";
    }

    readonly property color surfaceScrim: {
        if (themeId === "sumi-ink") return "#CC07070A";
        if (themeId === "kintsugi") return "#CC0A0A10";
        if (themeId === "nordic") return "#CC0D121A";
        if (themeId === "matcha") return "#CC0E1410";
        if (themeId === "terracotta") return "#CC130E0B";
        if (themeId === "yozakura") return "#CC0D0910";
        return "#CC09090D";
    }

    readonly property color drawerBg: {
        if (themeId === "sumi-ink") return "#FA0B0B0F";
        if (themeId === "kintsugi") return "#FA101018";
        if (themeId === "nordic") return "#FA121823";
        if (themeId === "matcha") return "#FA121915";
        if (themeId === "terracotta") return "#FA19120E";
        if (themeId === "yozakura") return "#FA150F18";
        return "#FA0E0E13";
    }

    readonly property color textPrimary: {
        if (themeId === "kintsugi") return "#f2f0f8";
        if (themeId === "nordic") return "#edf2f9";
        if (themeId === "matcha") return "#eeeae0";
        if (themeId === "terracotta") return "#f7efe6";
        if (themeId === "yozakura") return "#f9f2f6";
        return "#f6f3ec";
    }

    readonly property color textSub: {
        if (themeId === "kintsugi") return "#c3bfd2";
        if (themeId === "nordic") return "#b7c7dc";
        if (themeId === "matcha") return "#c1cbc0";
        if (themeId === "terracotta") return "#d2c0b0";
        if (themeId === "yozakura") return "#d0beca";
        return "#c6c1b8";
    }

    readonly property color textMuted: {
        if (themeId === "kintsugi") return "#7e798f";
        if (themeId === "nordic") return "#75889e";
        if (themeId === "matcha") return "#7d8a7d";
        if (themeId === "terracotta") return "#988473";
        if (themeId === "yozakura") return "#927c8b";
        return "#7b7670";
    }

    readonly property var validPlayers: {
        var list = Mpris.players ? Mpris.players.values : [];
        var res = [];
        for (var i = 0; i < list.length; i++) {
            var p = list[i];
            if (p && ((p.trackTitle || "") !== "" || p.isPlaying))
                res.push(p);
        }
        return res;
    }

    readonly property var activePlayer: {
        var list = ms.validPlayers;
        if (list.length === 0) return null;
        if (ms.playerIndex >= 0 && ms.playerIndex < list.length)
            return list[ms.playerIndex];
        for (var i = 0; i < list.length; i++) {
            if (list[i].isPlaying) return list[i];
        }
        return list[0];
    }

    function selectDefaultPlayer() {
        var list = ms.validPlayers;
        for (var i = 0; i < list.length; i++) {
            if (list[i].isPlaying) {
                ms.playerIndex = i;
                return;
            }
        }
        ms.playerIndex = 0;
    }

    function toggle() {
        if (ms.open && !ms.closing) close();
        else openStudio();
    }

    function openStudio() {
        closeUnloadTimer.stop();
        if (!ms.prefsLoaded) loadPrefs();
        ms.selectDefaultPlayer();
        ms.activeDrawer = "none";
        ms.closing = false;
        ms.open = true;
    }

    function close() {
        if (!ms.open || ms.closing) return;
        ms.activeDrawer = "none";
        ms.closing = true;
        closeUnloadTimer.restart();
    }

    function toggleDrawer(name) {
        ms.activeDrawer = (ms.activeDrawer === name) ? "none" : name;
    }

    function cycleMode() {
        if (ms.vizMode === "bars") ms.vizMode = "wave";
        else if (ms.vizMode === "wave") ms.vizMode = "radial";
        else ms.vizMode = "bars";
        savePrefs();
    }

    function setMode(m) {
        if (ms.vizMode === m) return;
        ms.vizMode = m;
        savePrefs();
    }

    function toggleColorSource() {
        ms.colorSource = (ms.colorSource === "theme") ? "art" : "theme";
        savePrefs();
    }

    function setSmoothPreset(p) {
        if (ms.smoothPreset === p) return;
        ms.smoothPreset = p;
        savePrefs();
    }

    function setGain(g) {
        var clamped = Math.max(0.5, Math.min(2.0, Math.round(g * 20) / 20));
        if (Math.abs(ms.vizGain - clamped) < 0.001) return;
        ms.vizGain = clamped;
        savePrefs();
    }

    function setDensity(d) {
        if (ms.vizDensity === d) return;
        ms.vizDensity = d;
        savePrefs();
    }

    function toggleMirrored() {
        ms.vizMirrored = !ms.vizMirrored;
        savePrefs();
    }

    function togglePeakCaps() {
        ms.vizPeakCaps = !ms.vizPeakCaps;
        savePrefs();
    }

    function formatDuration(sec) {
        if (isNaN(sec) || sec < 0) return "0:00";
        var s = Math.floor(sec);
        var hrs = Math.floor(s / 3600);
        var mins = Math.floor((s % 3600) / 60);
        var rem = s % 60;
        var remStr = rem < 10 ? ("0" + rem) : String(rem);
        if (hrs > 0) {
            var minStr = mins < 10 ? ("0" + mins) : String(mins);
            return hrs + ":" + minStr + ":" + remStr;
        }
        return mins + ":" + remStr;
    }

    function cycleLoop(p) {
        if (!p || !p.loopSupported) return;
        if (p.loopState === MprisLoopState.None)
            p.loopState = MprisLoopState.Playlist;
        else if (p.loopState === MprisLoopState.Playlist)
            p.loopState = MprisLoopState.Track;
        else
            p.loopState = MprisLoopState.None;
    }

    function openPlayerApp(p) {
        ms.close();
        if (p && p.canRaise) p.raise();
        else ms.toggleMusic();
    }

    function trackCacheKey(p) {
        if (!p) return "";
        // Prefer the URL: Firefox flickers the title ("X | YouTube Music" <-> "YouTube Music")
        // every time it re-sends Metadata, but the URL stays stable.
        var md = p.metadata || {};
        var url = md["xesam:url"] ? String(md["xesam:url"]) : "";
        if (url !== "") return (p.dbusName || p.identity || "") + "|" + url;
        var title = (p.trackTitle || "").trim();
        if (title === "") return "";
        return (p.dbusName || p.identity || "") + "|" + title + "|" + (p.trackArtist || "").trim();
    }

    function rawPlayerLength(p) {
        if (!p) return 0;
        if (p.lengthSupported && !isNaN(p.length) && p.length > 0)
            return p.length;
        if (p.metadata && p.metadata["mpris:length"] !== undefined) {
            var us = Number(p.metadata["mpris:length"]);
            if (!isNaN(us) && us >= 1000000) return us / 1000000.0;
        }
        return 0;
    }

    function rememberLength(p) {
        var key = ms.trackCacheKey(p);
        if (key === "") return;
        var len = ms.rawPlayerLength(p);
        if (len > 0 && ms.lengthCache[key] !== len) {
            var next = Object.assign({}, ms.lengthCache);
            var keys = Object.keys(next);
            if (keys.length > 24) delete next[keys[0]];
            next[key] = len;
            ms.lengthCache = next;
            ms.lengthCacheRev++;
        }
    }

    // ── Position tracker ──
    // Firefox reports MPRIS Position = 0 for the rest of a track after any seek (and its
    // Length is often missing). Its Seeked signal is still correct, so we anchor on Seeked
    // (and on our own seeks) and extrapolate while playing. Lives outside the LazyLoader so
    // the anchor survives closing/reopening the studio and catches seeks done in the browser.
    property var posAnchor: null   // { key, pos, at, playing }

    function anchorPos(a) {
        return a.pos + (a.playing ? (Date.now() - a.at) / 1000 : 0);
    }

    function setPositionAnchor(p, pos) {
        var key = ms.trackCacheKey(p);
        if (!p || key === "") { ms.posAnchor = null; return; }
        ms.posAnchor = { key: key, pos: Math.max(0, pos), at: Date.now(), playing: p.isPlaying };
    }

    // Seconds, or -1 when the player gives us no way to know.
    function trackedPosition(p) {
        if (!p) return -1;
        var a = ms.posAnchor;
        if (a && a.key === ms.trackCacheKey(p)) return ms.anchorPos(a);
        if (p.positionSupported) {
            var v = p.position;
            return (isNaN(v) || v < 0) ? 0 : v;
        }
        return -1;
    }

    Connections {
        target: ms.activePlayer
        function onIsPlayingChanged() {
            var p = ms.activePlayer;
            var a = ms.posAnchor;
            if (p && a && a.key === ms.trackCacheKey(p))
                ms.posAnchor = { key: a.key, pos: ms.anchorPos(a), at: Date.now(), playing: p.isPlaying };
        }
    }

    Process {
        id: seekedMon
        readonly property string busName: {
            var n = ms.activePlayer ? String(ms.activePlayer.dbusName || "") : "";
            if (n === "") return "";
            return n.indexOf("org.mpris.MediaPlayer2.") === 0 ? n : "org.mpris.MediaPlayer2." + n;
        }
        command: ["dbus-monitor", "--session",
            "type='signal',sender='" + busName + "',path='/org/mpris/MediaPlayer2',interface='org.mpris.MediaPlayer2.Player',member='Seeked'"]
        running: busName !== ""
        onBusNameChanged: {
            seekedMon.running = false;
            seekedMon.running = Qt.binding(function() { return seekedMon.busName !== ""; });
        }
        stdout: SplitParser {
            onRead: function(line) {
                var m = /^\s*int64\s+(-?\d+)/.exec(line);
                if (m) ms.setPositionAnchor(ms.activePlayer, Number(m[1]) / 1000000);
            }
        }
    }

    // Absolute seek via MPRIS SetPosition. Needed for Firefox: Quickshell won't set position
    // without a Length property, and Firefox maps relative Seek(offset) to the page's
    // seekforward/seekbackward actions, which YouTube Music treats as a fixed ±5 s.
    function setAbsolutePosition(p, sec) {
        if (!p || !p.canSeek || seekedMon.busName === "") return false;
        var raw = p.metadata ? p.metadata["mpris:trackid"] : undefined;
        if (raw === undefined || raw === null) return false;
        // Quickshell hands the object path over as an opaque QVariant(QDBusObjectPath, ...).
        var str = String(raw);
        var tid = str.charAt(0) === "/" ? str : ((/"(\/[^"]*)"/.exec(str) || [])[1] || "");
        if (tid === "") return false;
        Quickshell.execDetached(["gdbus", "call", "--session",
            "-d", seekedMon.busName, "-o", "/org/mpris/MediaPlayer2",
            "-m", "org.mpris.MediaPlayer2.Player.SetPosition",
            tid, String(Math.round(Math.max(0, sec) * 1000000))]);
        return true;
    }

    // When we don't know the length or have no trustworthy position, a zero-offset Seek makes
    // Firefox emit Seeked (true position) and re-send Metadata with mpris:length. Once per track.
    property string primedKey: ""
    function primePlayer(p, lengthKnown) {
        if (!p || !p.canSeek) return;
        var key = ms.trackCacheKey(p);
        if (key === "" || key === ms.primedKey) return;
        var a = ms.posAnchor;
        var haveAnchor = a && a.key === key;
        var posSuspicious = !p.positionSupported || isNaN(p.position) || p.position < 1;
        if (lengthKnown && (haveAnchor || !posSuspicious)) return;
        ms.primedKey = key;
        p.seek(0);
    }

    function cleanAudioLabel(node) {
        if (!node) return "No Output";
        var props = node.properties || {};
        var s = node.description || props["node.description"] || node.nickname || props["node.nick"] || node.name || "Audio Device";
        var prefixes = [
            "Radeon High Definition Audio Controller ",
            "Ryzen HD Audio Controller ",
            "Built-in Audio ",
            "HD-Audio Generic "
        ];
        for (var i = 0; i < prefixes.length; i++) {
            if (s.indexOf(prefixes[i]) === 0) s = s.slice(prefixes[i].length);
        }
        s = s.replace(/ \(Stereo\)$/, "").replace(/ Output$/, "").replace(/ Analog Stereo$/, "").replace(/ Mono$/, "");
        var hdmiMatch = s.match(/^HDMI \/ DisplayPort (\d+)(?: Output)?(?:\s*\[(.+)\])?$/);
        if (hdmiMatch)
            s = "HDMI " + hdmiMatch[1] + (hdmiMatch[2] ? (" · " + hdmiMatch[2]) : "");
        if (s === "Speaker") s = "Laptop Speaker";
        return s.trim() !== "" ? s.trim() : (node.name || "Audio Device");
    }

    function audioDeviceKind(node) {
        if (!node) return "";
        var props = node.properties || {};
        var bus = String(props["device.bus"] || "").toLowerCase();
        var name = String(node.name || "").toLowerCase();
        var desc = String(node.description || "").toLowerCase();
        if (bus === "bluetooth" || name.indexOf("bluez") !== -1) return "Bluetooth";
        if (bus === "usb" || name.indexOf("usb") !== -1) return "USB";
        if (name.indexOf("hdmi") !== -1 || desc.indexOf("hdmi") !== -1 || desc.indexOf("displayport") !== -1) return "Display";
        if (bus === "pci" || name.indexOf("pci-") !== -1) return "Built-in";
        return "Audio";
    }

    function sinkIcon(node, muted, pct) {
        if (muted || pct === 0) return "󰝟";
        if (!node) return "󰕾";
        var kind = audioDeviceKind(node);
        var desc = String(node.description || "").toLowerCase();
        var icon = String((node.properties && node.properties["device.icon-name"]) || "").toLowerCase();
        if (kind === "Bluetooth") return "󰂯";
        if (desc.indexOf("headphone") !== -1 || desc.indexOf("headset") !== -1 || icon.indexOf("headphone") !== -1 || icon.indexOf("headset") !== -1)
            return "󰋋";
        if (kind === "Display") return "󰍹";
        if (pct < 35) return "󰕿";
        if (pct < 70) return "󰖀";
        return "󰕾";
    }

    function safeNodeVol(node) {
        if (!node || !node.audio) return 0;
        var v = node.audio.volume;
        if (isNaN(v) || v < 0) return 0;
        return Math.min(1.0, v);
    }

    function setNodeVol(node, frac) {
        if (!node || !node.audio) return;
        var v = Math.max(0.0, Math.min(1.0, frac));
        if (v > 0 && node.audio.muted) node.audio.muted = false;
        node.audio.volume = v;
    }

    function appTitle(node) {
        if (!node) return "Application";
        var props = node.properties || {};
        return props["application.name"] || node.description || node.nickname || node.name || "Application";
    }

    function loadPrefs() {
        ms.prefsLoaded = true;
        loadPrefsProc.running = false;
        loadPrefsProc.running = true;
    }

    function savePrefs() {
        var payload = JSON.stringify({
            vizMode: ms.vizMode,
            colorSource: ms.colorSource,
            smoothPreset: ms.smoothPreset,
            vizGain: ms.vizGain,
            vizDensity: ms.vizDensity,
            vizMirrored: ms.vizMirrored,
            vizPeakCaps: ms.vizPeakCaps
        });
        savePrefsProc.running = false;
        savePrefsProc.command = [
            "sh", "-c",
            "mkdir -p \"$HOME/.config/hypr-themes\" && printf '%s\\n' \"$1\" > \"$HOME/.config/hypr-themes/mediastudio.json\"",
            "sh", payload
        ];
        savePrefsProc.running = true;
    }

    Process {
        id: loadPrefsProc
        running: false
        command: ["sh", "-c", "cat \"$HOME/.config/hypr-themes/mediastudio.json\" 2>/dev/null || true"]
        stdout: SplitParser {
            onRead: function(line) {
                var s = line.trim();
                if (s === "") return;
                try {
                    var obj = JSON.parse(s);
                    if (obj.vizMode === "bars" || obj.vizMode === "wave" || obj.vizMode === "radial")
                        ms.vizMode = obj.vizMode;
                    if (obj.colorSource === "theme" || obj.colorSource === "art")
                        ms.colorSource = obj.colorSource;
                    if (obj.smoothPreset === "snappy" || obj.smoothPreset === "silky" || obj.smoothPreset === "dreamy")
                        ms.smoothPreset = obj.smoothPreset;
                    if (typeof obj.vizGain === "number" && obj.vizGain >= 0.5 && obj.vizGain <= 2.0)
                        ms.vizGain = obj.vizGain;
                    if (obj.vizDensity === 32 || obj.vizDensity === 48 || obj.vizDensity === 64)
                        ms.vizDensity = obj.vizDensity;
                    if (typeof obj.vizMirrored === "boolean")
                        ms.vizMirrored = obj.vizMirrored;
                    if (typeof obj.vizPeakCaps === "boolean")
                        ms.vizPeakCaps = obj.vizPeakCaps;
                } catch (e) {}
            }
        }
    }

    Process {
        id: savePrefsProc
        running: false
    }

    Timer {
        id: closeUnloadTimer
        interval: 175
        repeat: false
        onTriggered: {
            if (ms.closing) {
                ms.open = false;
                ms.closing = false;
            }
        }
    }

    onValidPlayersChanged: {
        if (ms.playerIndex >= ms.validPlayers.length)
            ms.selectDefaultPlayer();
    }

    // ── ZERO RAM & ZERO SUBPROCESSES WHEN CLOSED ──
    LazyLoader {
        active: ms.open

        PanelWindow {
            id: studioWin

            property bool _focusReleased: false
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-mediastudio"
            WlrLayershell.keyboardFocus: studioWin._focusReleased ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            Timer {
                interval: 60
                running: true
                onTriggered: studioWin._focusReleased = true
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            readonly property var pl: ms.activePlayer
            readonly property bool playing: pl !== null && pl.isPlaying
            readonly property real effectiveLength: {
                var _rev = ms.lengthCacheRev;
                if (!pl) return 0;
                if (pl.lengthSupported && !isNaN(pl.length) && pl.length > 0)
                    return pl.length;
                if (pl.metadata && pl.metadata["mpris:length"] !== undefined) {
                    var us = Number(pl.metadata["mpris:length"]);
                    if (!isNaN(us) && us >= 1000000) return us / 1000000.0;
                }
                var key = ms.trackCacheKey(pl);
                return (key !== "" && ms.lengthCache[key] > 0) ? ms.lengthCache[key] : 0;
            }
            readonly property bool hasLength: effectiveLength > 0
            readonly property bool canRelativeSeek: pl !== null && pl.canSeek
            readonly property bool canSeek: hasLength && canRelativeSeek
            readonly property bool hasPlayerVolume: pl !== null && pl.volumeSupported
            readonly property real safePlayerVol: (pl && hasPlayerVolume && !isNaN(pl.volume)) ? Math.max(0, Math.min(1, pl.volume)) : 1.0
            readonly property string artUrl: (pl && pl.trackArtUrl) ? String(pl.trackArtUrl) : ""
            readonly property string rawTitle: pl ? (pl.trackTitle || "").trim() : ""
            readonly property string trackArtist: pl ? (pl.trackArtist || "").trim() : ""
            readonly property string trackAlbum: pl ? (pl.trackAlbum || "").trim() : ""
            readonly property string sourceLabel: {
                if (!pl) return "NO PLAYER";
                var id = (pl.identity || "").trim();
                return id !== "" ? id.toUpperCase() : "MEDIA";
            }

            // Clean trailing " | YouTube Music" or " - YouTube" from browser tab titles
            readonly property string displayTitle: {
                if (rawTitle === "") return "No Active Track";
                return rawTitle.replace(/\s*\|\s*(YouTube Music|YouTube|Spotify|SoundCloud)$/i, "").trim();
            }
            readonly property string subtitleText: {
                if (!pl) return "";
                if (trackArtist !== "" && trackAlbum !== "" && trackAlbum !== rawTitle)
                    return trackArtist + "  ·  " + trackAlbum;
                if (trackArtist !== "") return trackArtist;
                if (trackAlbum !== "") return trackAlbum;
                var m = rawTitle.match(/\s*\|\s*(YouTube Music|YouTube|Spotify|SoundCloud)$/i);
                return m ? m[1] : "";
            }

            // Dynamic visualizer palette (Theme vs Album Art)
            property color artAccent: ms.accentColor
            property color artSecondary: ms.accentAlt
            property bool hasArtPalette: false
            readonly property color vizPrimary: (ms.colorSource === "art" && hasArtPalette) ? artAccent : ms.accentColor
            readonly property color vizSecondary: (ms.colorSource === "art" && hasArtPalette) ? artSecondary : ms.accentAlt

            // Playback position & scrub state
            property real livePos: Math.max(0, ms.trackedPosition(pl))
            property bool seeking: false
            property real dragFrac: 0
            property real hoverSeekFrac: 0
            property string statusFlash: ""

            // Spectrum engine state
            property bool cavaMissing: false
            property bool cavaAlive: false
            property var rawBins: []
            property var smoothBins: []
            property var trailBins: []
            property var peakCaps: []
            property real bassEnergy: 0.0
            property real midEnergy: 0.0
            property real waveTick: 0.0
            property int cavaSilentFrames: 0

            // PipeWire output devices & playback streams
            readonly property var allPwNodes: Pipewire.nodes.values
            readonly property var sinks: {
                var list = [];
                for (var i = 0; i < allPwNodes.length; i++) {
                    var n = allPwNodes[i];
                    if (!n || !n.audio) continue;
                    if (n.type === PwNodeType.AudioSink) list.push(n);
                }
                var activeId = Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.id : -1;
                function rank(n) {
                    if (n.id === activeId) return 0;
                    var k = ms.audioDeviceKind(n);
                    if (k === "USB" || k === "Bluetooth") return 1;
                    if (k === "Built-in") return 2;
                    if (k === "Display") return 3;
                    return 4;
                }
                list.sort(function(a, b) {
                    var ra = rank(a), rb = rank(b);
                    if (ra !== rb) return ra - rb;
                    return ms.cleanAudioLabel(a).localeCompare(ms.cleanAudioLabel(b));
                });
                return list;
            }
            readonly property var appStreams: {
                var list = [];
                for (var i = 0; i < allPwNodes.length; i++) {
                    var n = allPwNodes[i];
                    if (!n || !n.audio) continue;
                    if (n.type === PwNodeType.AudioOutStream) list.push(n);
                }
                return list;
            }
            readonly property var activeSink: Pipewire.defaultAudioSink
            readonly property bool sinkMuted: activeSink && activeSink.audio ? activeSink.audio.muted : false
            readonly property real sinkVol: ms.safeNodeVol(activeSink)

            PwObjectTracker {
                objects: {
                    var list = [];
                    if (Pipewire.defaultAudioSink) list.push(Pipewire.defaultAudioSink);
                    for (var i = 0; i < studioWin.sinks.length; i++) list.push(studioWin.sinks[i]);
                    for (var j = 0; j < studioWin.appStreams.length; j++) list.push(studioWin.appStreams[j]);
                    return list;
                }
            }

            PwNodePeakMonitor {
                id: fallbackPeak
                node: studioWin.cavaMissing ? Pipewire.defaultAudioSink : null
                enabled: studioWin.cavaMissing && ms.open && !ms.closing
            }

            function initBins() {
                var n = ms.vizDensity;
                var r = [], s = [], t = [], p = [];
                for (var i = 0; i < n; i++) {
                    r.push(0); s.push(0); t.push(0); p.push(0);
                }
                studioWin.rawBins = r;
                studioWin.smoothBins = s;
                studioWin.trailBins = t;
                studioWin.peakCaps = p;
            }

            function flash(msg) {
                studioWin.statusFlash = msg;
                flashTimer.restart();
            }

            function syncPos(resetIfUnsupported) {
                if (studioWin.seeking) return;
                var t = ms.trackedPosition(studioWin.pl);
                if (t >= 0) {
                    studioWin.livePos = studioWin.hasLength ? Math.min(studioWin.effectiveLength, t) : t;
                } else if (resetIfUnsupported || !studioWin.pl) {
                    studioWin.livePos = 0;
                }
            }

            function seekBy(deltaSec) {
                var p = studioWin.pl;
                if (!p) return;
                if (studioWin.hasLength && p.positionSupported && p.lengthSupported && p.length > 0) {
                    var target = Math.max(0, Math.min(studioWin.effectiveLength, studioWin.livePos + deltaSec));
                    p.position = target;
                    studioWin.livePos = target;
                    ms.setPositionAnchor(p, target);
                } else if (studioWin.hasLength && ms.setAbsolutePosition(p, Math.max(0, Math.min(studioWin.effectiveLength, studioWin.livePos + deltaSec)))) {
                    studioWin.livePos = Math.max(0, Math.min(studioWin.effectiveLength, studioWin.livePos + deltaSec));
                    ms.setPositionAnchor(p, studioWin.livePos);
                } else if (p.canSeek) {
                    p.seek(deltaSec);
                    if (studioWin.hasLength) {
                        studioWin.livePos = Math.max(0, Math.min(studioWin.effectiveLength, studioWin.livePos + deltaSec));
                        ms.setPositionAnchor(p, studioWin.livePos);
                    }
                }
                flash((deltaSec > 0 ? "+" : "") + deltaSec + "S");
            }

            function seekTo(targetSec) {
                var p = studioWin.pl;
                if (!p || !studioWin.hasLength) return;
                var clamped = Math.max(0, Math.min(studioWin.effectiveLength, targetSec));
                if (p.positionSupported && p.lengthSupported && p.length > 0) p.position = clamped;
                else if (!ms.setAbsolutePosition(p, clamped) && p.canSeek) p.seek(clamped - studioWin.livePos);
                studioWin.livePos = clamped;
                ms.setPositionAnchor(p, clamped);
            }

            function adjustVolume(delta) {
                if (studioWin.activeSink && studioWin.activeSink.audio) {
                    var next = Math.max(0, Math.min(1, studioWin.sinkVol + delta));
                    ms.setNodeVol(studioWin.activeSink, next);
                    flash("VOL " + Math.round(next * 100) + "%");
                } else if (studioWin.pl && studioWin.hasPlayerVolume) {
                    var pv = Math.max(0, Math.min(1, studioWin.safePlayerVol + delta));
                    studioWin.pl.volume = pv;
                    flash("VOL " + Math.round(pv * 100) + "%");
                }
            }

            function toggleMute() {
                if (studioWin.activeSink && studioWin.activeSink.audio) {
                    studioWin.activeSink.audio.muted = !studioWin.activeSink.audio.muted;
                    flash(studioWin.activeSink.audio.muted ? "MUTED" : "UNMUTED");
                }
            }

            function extractArtColors(url) {
                if (!url || url === "") {
                    studioWin.hasArtPalette = false;
                    return;
                }
                if (ms.artColorCache[url]) {
                    var c = ms.artColorCache[url];
                    studioWin.artAccent = c.primary;
                    studioWin.artSecondary = c.secondary;
                    studioWin.hasArtPalette = true;
                    return;
                }
                artColorProc.running = false;
                artColorProc.targetUrl = url;
                artColorProc.command = [
                    "python3", "-c",
                    "import sys, os, subprocess, colorsys, urllib.request, tempfile\n" +
                    "url = sys.argv[1]\n" +
                    "tmp = None\n" +
                    "try:\n" +
                    "    if url.startswith('file://'):\n" +
                    "        path = urllib.request.url2pathname(url[7:])\n" +
                    "    elif url.startswith('http://') or url.startswith('https://'):\n" +
                    "        req = urllib.request.Request(url, headers={'User-Agent': 'QuickshellMediaStudio/1.0'})\n" +
                    "        data = urllib.request.urlopen(req, timeout=4).read()\n" +
                    "        f = tempfile.NamedTemporaryFile(delete=False, suffix='.img')\n" +
                    "        f.write(data); f.close(); tmp = f.name; path = tmp\n" +
                    "    else:\n" +
                    "        path = url\n" +
                    "    out = subprocess.check_output(['magick', path + '[0]', '-resize', '24x24!', '-colors', '12', '-format', '%c', 'histogram:info:-'], stderr=subprocess.DEVNULL, text=True)\n" +
                    "    cands = []\n" +
                    "    for line in out.splitlines():\n" +
                    "        parts = line.split()\n" +
                    "        if len(parts) < 3: continue\n" +
                    "        cnt = int(parts[0].rstrip(':'))\n" +
                    "        hx = next((p for p in parts if p.startswith('#') and len(p) >= 7), None)\n" +
                    "        if not hx: continue\n" +
                    "        r, g, b = int(hx[1:3],16)/255.0, int(hx[3:5],16)/255.0, int(hx[5:7],16)/255.0\n" +
                    "        h, s, v = colorsys.rgb_to_hsv(r, g, b)\n" +
                    "        if v < 0.18 or v > 0.96: continue\n" +
                    "        score = (s ** 1.4) * (0.45 + 0.55 * v) * (cnt ** 0.25)\n" +
                    "        cands.append((score, h, s, v))\n" +
                    "    cands.sort(reverse=True)\n" +
                    "    if cands:\n" +
                    "        _, h, s, v = cands[0]\n" +
                    "        s1 = max(0.45, min(0.88, s * 1.15))\n" +
                    "        v1 = max(0.68, min(0.95, max(v, 0.78)))\n" +
                    "        r1, g1, b1 = colorsys.hsv_to_rgb(h, s1, v1)\n" +
                    "        p1 = '#%02x%02x%02x' % (int(r1*255), int(g1*255), int(b1*255))\n" +
                    "        r2, g2, b2 = colorsys.hsv_to_rgb((h + 0.08) % 1.0, max(0.35, s1 * 0.85), max(0.42, v1 * 0.65))\n" +
                    "        p2 = '#%02x%02x%02x' % (int(r2*255), int(g2*255), int(b2*255))\n" +
                    "        print(p1 + '|' + p2)\n" +
                    "except Exception:\n" +
                    "    pass\n" +
                    "finally:\n" +
                    "    if tmp and os.path.exists(tmp): os.unlink(tmp)\n",
                    url
                ];
                artColorProc.running = true;
            }

            function ingestCavaLine(line) {
                var trimmed = line.trim();
                if (trimmed === "") return;
                if (trimmed === "__NO_CAVA__") {
                    studioWin.cavaMissing = true;
                    studioWin.cavaAlive = false;
                    return;
                }
                studioWin.cavaMissing = false;
                studioWin.cavaAlive = true;

                var parts = trimmed.split(";");
                var src = [];
                var maxSeen = 0;
                for (var i = 0; i < parts.length; i++) {
                    if (parts[i] === "") continue;
                    var v = parseInt(parts[i], 10);
                    if (isNaN(v)) continue;
                    var norm = Math.max(0, Math.min(1.0, v / 1000.0));
                    src.push(norm);
                    if (norm > maxSeen) maxSeen = norm;
                }
                if (src.length === 0) return;

                if (maxSeen < 0.004) studioWin.cavaSilentFrames = Math.min(120, studioWin.cavaSilentFrames + 1);
                else studioWin.cavaSilentFrames = 0;

                var n = ms.vizDensity;
                if (studioWin.rawBins.length !== n) studioWin.initBins();

                var out = studioWin.rawBins;
                var sl = src.length;
                for (var j = 0; j < n; j++) {
                    var pos = (j / Math.max(1, n - 1)) * (sl - 1);
                    var lo = Math.floor(pos);
                    var hi = Math.min(sl - 1, lo + 1);
                    var frac = pos - lo;
                    var val = src[lo] * (1 - frac) + src[hi] * frac;
                    var gained = val * ms.vizGain;
                    out[j] = gained > 1.0 ? (1.0 - 0.12 / (gained + 0.12)) : gained;
                }
            }

            function stepVisualizer() {
                var n = ms.vizDensity;
                if (studioWin.smoothBins.length !== n) studioWin.initBins();

                studioWin.waveTick = (studioWin.waveTick + 0.045) % 628.318;

                var atk = 0.50;
                var dec = 0.15;
                var trailRate = 0.08;
                var peakFall = 0.009;
                if (ms.smoothPreset === "snappy") { atk = 0.78; dec = 0.26; trailRate = 0.15; peakFall = 0.016; }
                else if (ms.smoothPreset === "dreamy") { atk = 0.26; dec = 0.08; trailRate = 0.045; peakFall = 0.006; }

                if (studioWin.cavaMissing) {
                    var pk = 0.0;
                    if (fallbackPeak.peaks && fallbackPeak.peaks.length > 0) {
                        for (var k = 0; k < fallbackPeak.peaks.length; k++)
                            pk = Math.max(pk, fallbackPeak.peaks[k]);
                    }
                    var drive = pk > 0.005 ? Math.min(1.0, pk * 1.45 * ms.vizGain)
                                           : (studioWin.playing ? 0.34 * ms.vizGain : 0.02);
                    for (var f = 0; f < n; f++) {
                        var u = f / Math.max(1, n - 1);
                        var bell = Math.sin(u * Math.PI);
                        var w1 = 0.5 + 0.5 * Math.sin(studioWin.waveTick * 2.4 + f * 0.40);
                        var w2 = 0.5 + 0.5 * Math.cos(studioWin.waveTick * 3.7 - f * 0.25);
                        studioWin.rawBins[f] = Math.min(1.0, drive * (0.28 + 0.72 * bell) * (0.48 * w1 + 0.52 * w2));
                    }
                } else if (studioWin.cavaSilentFrames > 45 && !studioWin.playing) {
                    for (var z = 0; z < n; z++) {
                        studioWin.rawBins[z] = 0.018 + 0.012 * Math.sin(studioWin.waveTick * 0.8 + z * 0.22);
                    }
                }

                var raw = studioWin.rawBins;
                var sm = studioWin.smoothBins;
                var tr = studioWin.trailBins;
                var caps = studioWin.peakCaps;
                var bassSum = 0;
                var bassCount = Math.max(1, Math.floor(n * 0.18));
                var midSum = 0;
                var midStart = bassCount;
                var midEnd = Math.max(midStart + 1, Math.floor(n * 0.62));

                for (var i = 0; i < n; i++) {
                    var target = raw[i] || 0;
                    var cur = sm[i] || 0;
                    var next = target > cur ? (cur + (target - cur) * atk) : (cur + (target - cur) * dec);
                    sm[i] = next;
                    tr[i] = tr[i] + (next - tr[i]) * trailRate;

                    if (next > caps[i]) caps[i] = next;
                    else caps[i] = Math.max(next, caps[i] - peakFall);

                    if (i < bassCount) bassSum += next;
                    else if (i < midEnd) midSum += next;
                }

                studioWin.bassEnergy = bassSum / bassCount;
                studioWin.midEnergy = midSum / Math.max(1, midEnd - midStart);

                if (vizCanvas) vizCanvas.requestPaint();
            }

            // Lazy-spawned cava PipeWire backend (killed immediately on close)
            Process {
                id: cavaProc
                running: true
                command: [
                    "sh", "-c",
                    "if ! command -v cava >/dev/null 2>&1; then echo '__NO_CAVA__'; exit 0; fi\n" +
                    "cfg=\"/tmp/qs-mediastudio-cava.conf\"\n" +
                    "cat > \"$cfg\" <<'EOF'\n" +
                    "[general]\n" +
                    "framerate = 60\n" +
                    "bars = 48\n" +
                    "autosens = 1\n" +
                    "sensitivity = 100\n" +
                    "lower_cutoff_freq = 45\n" +
                    "higher_cutoff_freq = 14000\n" +
                    "[input]\n" +
                    "method = pipewire\n" +
                    "source = auto\n" +
                    "[output]\n" +
                    "method = raw\n" +
                    "raw_target = /dev/stdout\n" +
                    "data_format = ascii\n" +
                    "ascii_max_range = 1000\n" +
                    "channels = mono\n" +
                    "[smoothing]\n" +
                    "monstercat = 1\n" +
                    "waves = 0\n" +
                    "noise_reduction = 56\n" +
                    "EOF\n" +
                    "exec cava -p \"$cfg\"\n"
                ]
                stdout: SplitParser {
                    onRead: function(line) { studioWin.ingestCavaLine(line); }
                }
                onExited: function(code, status) {
                    studioWin.cavaAlive = false;
                    if (code !== 0) studioWin.cavaMissing = true;
                }
            }

            Process {
                id: artColorProc
                property string targetUrl: ""
                running: false
                stdout: SplitParser {
                    onRead: function(line) {
                        var parts = line.trim().split("|");
                        if (parts.length === 2 && parts[0].startsWith("#") && parts[1].startsWith("#")) {
                            var cache = Object.assign({}, ms.artColorCache);
                            var keys = Object.keys(cache);
                            if (keys.length > 20) delete cache[keys[0]];
                            cache[artColorProc.targetUrl] = { primary: parts[0], secondary: parts[1] };
                            ms.artColorCache = cache;
                            if (artColorProc.targetUrl === studioWin.artUrl) {
                                studioWin.artAccent = parts[0];
                                studioWin.artSecondary = parts[1];
                                studioWin.hasArtPalette = true;
                            }
                        }
                    }
                }
            }

            Timer {
                interval: 16
                running: ms.open && !ms.closing
                repeat: true
                onTriggered: studioWin.stepVisualizer()
            }

            Timer {
                interval: 300
                running: ms.open && !ms.closing && studioWin.playing && studioWin.hasLength
                repeat: true
                onTriggered: {
                    if (ms.trackedPosition(studioWin.pl) >= 0) {
                        studioWin.syncPos(false);
                    } else if (!studioWin.seeking) {
                        studioWin.livePos = Math.min(studioWin.effectiveLength, studioWin.livePos + 0.3);
                    }
                }
            }

            Timer {
                id: primeTimer
                interval: 500
                onTriggered: ms.primePlayer(studioWin.pl, studioWin.hasLength)
            }

            Timer {
                id: flashTimer
                interval: 1000
                repeat: false
                onTriggered: studioWin.statusFlash = ""
            }

            Connections {
                target: studioWin.pl
                function onPositionChanged() { studioWin.syncPos(false); }
                function onLengthChanged() { ms.rememberLength(studioWin.pl); }
                function onMetadataChanged() { ms.rememberLength(studioWin.pl); }
                function onTrackChanged() {
                    ms.rememberLength(studioWin.pl);
                    primeTimer.restart();
                    studioWin.syncPos(true);
                }
            }

            onPlChanged: {
                ms.primePlayer(pl, hasLength);
                ms.rememberLength(pl);
                syncPos(true);
                extractArtColors(artUrl);
            }
            onArtUrlChanged: extractArtColors(artUrl)

            Connections {
                target: ms
                function onVizDensityChanged() { studioWin.initBins(); }
            }

            Component.onCompleted: {
                initBins();
                ms.rememberLength(pl);
                ms.primePlayer(pl, hasLength);
                syncPos(true);
                extractArtColors(artUrl);
            }

            Component.onDestruction: {
                cavaProc.running = false;
                artColorProc.running = false;
            }

            Item {
                id: studioRoot
                anchors.fill: parent
                focus: true

                Keys.onEscapePressed: {
                    if (ms.activeDrawer !== "none") ms.activeDrawer = "none";
                    else ms.close();
                }

                Keys.onPressed: function(ev) {
                    if (ev.key === Qt.Key_Question || (ev.key === Qt.Key_Slash && (ev.modifiers & Qt.ShiftModifier))) {
                        ms.toggleDrawer("shortcuts");
                        ev.accepted = true;
                        return;
                    }
                    if (ev.key === Qt.Key_Space) {
                        if (studioWin.pl) {
                            studioWin.pl.togglePlaying();
                            studioWin.flash(studioWin.playing ? "PAUSED" : "PLAYING");
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Right) {
                        studioWin.seekBy((ev.modifiers & Qt.ShiftModifier) ? 15 : 5);
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Left) {
                        studioWin.seekBy((ev.modifiers & Qt.ShiftModifier) ? -15 : -5);
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Up) {
                        studioWin.adjustVolume(0.05);
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Down) {
                        studioWin.adjustVolume(-0.05);
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_M) {
                        studioWin.toggleMute();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_N) {
                        if (studioWin.pl && studioWin.pl.canGoNext) {
                            studioWin.pl.next();
                            studioWin.flash("NEXT");
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_P) {
                        if (studioWin.pl && studioWin.pl.canGoPrevious) {
                            studioWin.pl.previous();
                            studioWin.flash("PREVIOUS");
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_V) {
                        ms.cycleMode();
                        studioWin.flash(ms.vizMode.toUpperCase());
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_C) {
                        ms.toggleColorSource();
                        studioWin.flash(ms.colorSource === "art" ? "ALBUM COLOR" : "THEME COLOR");
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_A) {
                        ms.toggleDrawer("audio");
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_T) {
                        ms.toggleDrawer("tuning");
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Tab) {
                        if (ms.validPlayers.length > 1) {
                            ms.playerIndex = (ms.playerIndex + 1) % ms.validPlayers.length;
                            studioWin.flash(studioWin.sourceLabel);
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_O) {
                        ms.openPlayerApp(studioWin.pl);
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_BracketRight) {
                        ms.setGain(ms.vizGain + 0.1);
                        studioWin.flash("GAIN " + ms.vizGain.toFixed(1) + "×");
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_BracketLeft) {
                        ms.setGain(ms.vizGain - 0.1);
                        studioWin.flash("GAIN " + ms.vizGain.toFixed(1) + "×");
                        ev.accepted = true;
                    }
                }

                // Soft dimmed backdrop
                Rectangle {
                    anchors.fill: parent
                    color: "#72030306"
                    opacity: ms.closing ? 0 : (deckShell.entered ? 1 : 0)
                    Behavior on opacity { NumberAnimation { duration: ms.closing ? 140 : 185; easing.type: Easing.OutCubic } }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: ms.close()
                    }
                }

                // ── SINGLE UNIFIED HI-FI MONOLITH (ZERO BOX-IN-BOX CLUTTER) ──
                Item {
                    id: deckShell
                    anchors.centerIn: parent
                    width: Math.min(studioWin.width - 72, 684)
                    height: Math.min(studioWin.height - 72, ms.vizMode === "radial" ? 448 : (studioWin.hasLength ? 396 : 368))

                    property bool entered: false
                    opacity: ms.closing ? 0 : (entered ? 1 : 0)
                    scale: ms.closing ? 0.955 : (entered ? 1.0 : 0.945)

                    Component.onCompleted: entered = true

                    Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutExpo } }
                    Behavior on opacity { NumberAnimation { duration: ms.closing ? 140 : 190; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: ms.closing ? 155 : 260; easing.type: Easing.OutExpo } }

                    WheelHandler {
                        target: null
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: function(ev) {
                            if (ms.activeDrawer !== "none") return;
                            studioWin.adjustVolume(ev.angleDelta.y > 0 ? 0.05 : -0.05);
                        }
                    }

                    ClippingRectangle {
                        id: cardClip
                        anchors.fill: parent
                        radius: ms.cardRadius
                        color: ms.surfaceBase

                        MouseArea {
                            anchors.fill: parent
                            onClicked: if (ms.activeDrawer !== "none") ms.activeDrawer = "none"
                        }

                        // Soft full-bleed ambient art glow wash
                        Image {
                            id: ambientArt
                            anchors.fill: parent
                            source: studioWin.artUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            sourceSize: Qt.size(160, 160)
                            visible: false
                            layer.enabled: status === Image.Ready
                        }

                        MultiEffect {
                            anchors.fill: parent
                            source: ambientArt
                            visible: ambientArt.status === Image.Ready
                            opacity: studioWin.playing ? (0.48 + studioWin.bassEnergy * 0.20) : 0.24
                            blurEnabled: true
                            blur: 0.95
                            blurMax: 56
                            saturation: 0.62
                            brightness: -0.14
                            autoPaddingEnabled: false
                            Behavior on opacity { NumberAnimation { duration: 240 } }
                        }

                        // Deep seamless vertical vignette dissolve
                        Rectangle {
                            anchors.fill: parent
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: ambientArt.status === Image.Ready ? ms.surfaceScrim : ms.surfaceBase }
                                GradientStop { position: 0.55; color: ms.surfaceBase }
                                GradientStop { position: 1.0; color: "#FC060609" }
                            }
                        }

                        // ── FULL-BLEED 60FPS SPECTRUM CANVAS (SEAMLESSLY INTEGRATED INTO THE MONOLITH) ──
                        Canvas {
                            id: vizCanvas
                            anchors.fill: parent
                            antialiasing: true

                            onPaint: {
                                var ctx = getContext("2d");
                                var w = width;
                                var h = height;
                                ctx.clearRect(0, 0, w, h);

                                var bins = studioWin.smoothBins;
                                var trail = studioWin.trailBins;
                                var caps = studioWin.peakCaps;
                                var n = bins.length;
                                if (n === 0 || w <= 0 || h <= 0) return;

                                var c1 = studioWin.vizPrimary;
                                var c2 = studioWin.vizSecondary;
                                var r1 = Math.round(c1.r * 255), g1 = Math.round(c1.g * 255), b1 = Math.round(c1.b * 255);
                                var r2 = Math.round(c2.r * 255), g2 = Math.round(c2.g * 255), b2 = Math.round(c2.b * 255);

                                var footerReserve = studioWin.hasLength ? 104 : 78;
                                var stageTop = 148;
                                var stageBottom = h - footerReserve;

                                // True smooth radial light bloom (fades to 0 alpha smoothly — never a flat circle!)
                                var bloomCx = w * 0.5;
                                var bloomCy = ms.vizMode === "radial" ? (h * 0.41) : (stageTop + (stageBottom - stageTop) * 0.68);
                                var bloomR = Math.min(w, h) * (0.48 + studioWin.bassEnergy * 0.16);
                                var bloom = ctx.createRadialGradient(bloomCx, bloomCy, 0, bloomCx, bloomCy, bloomR);
                                bloom.addColorStop(0.0, "rgba(" + r1 + "," + g1 + "," + b1 + "," + (0.09 + studioWin.bassEnergy * 0.16).toFixed(3) + ")");
                                bloom.addColorStop(0.45, "rgba(" + r2 + "," + g2 + "," + b2 + "," + (0.03 + studioWin.midEnergy * 0.06).toFixed(3) + ")");
                                bloom.addColorStop(1.0, "rgba(" + r2 + "," + g2 + "," + b2 + ",0.0)");
                                ctx.fillStyle = bloom;
                                ctx.fillRect(0, 0, w, h);

                                if (ms.vizMode === "bars") {
                                    var padX = 28;
                                    var usableW = w - padX * 2;
                                    var usableH = Math.max(56, stageBottom - stageTop - 16);
                                    var baseY = ms.vizMirrored ? (stageTop + usableH * 0.56) : (stageBottom - 18);
                                    var maxBarH = ms.vizMirrored ? (usableH * 0.50) : (usableH - 6);
                                    var gap = n >= 60 ? 2.5 : (n >= 44 ? 3.5 : 4.5);
                                    var barW = Math.max(2, (usableW - (n - 1) * gap) / n);
                                    var rad = ms.isSumi ? 1 : Math.min(barW * 0.5, 2.5);

                                    // Delicate horizon hairline
                                    var lineGrad = ctx.createLinearGradient(padX, 0, w - padX, 0);
                                    lineGrad.addColorStop(0.0, "rgba(255,255,255,0.0)");
                                    lineGrad.addColorStop(0.15, "rgba(255,255,255,0.10)");
                                    lineGrad.addColorStop(0.85, "rgba(255,255,255,0.10)");
                                    lineGrad.addColorStop(1.0, "rgba(255,255,255,0.0)");
                                    ctx.fillStyle = lineGrad;
                                    ctx.fillRect(padX, baseY, usableW, 1);

                                    var barGrad = ctx.createLinearGradient(0, baseY - maxBarH, 0, baseY);
                                    barGrad.addColorStop(0.0, "rgba(255,255,255,0.96)");
                                    barGrad.addColorStop(0.22, "rgba(" + r1 + "," + g1 + "," + b1 + ",0.96)");
                                    barGrad.addColorStop(0.75, "rgba(" + r1 + "," + g1 + "," + b1 + ",0.62)");
                                    barGrad.addColorStop(1.0, "rgba(" + r2 + "," + g2 + "," + b2 + ",0.28)");

                                    var refGrad = ctx.createLinearGradient(0, baseY + 2, 0, baseY + 26);
                                    refGrad.addColorStop(0.0, "rgba(" + r1 + "," + g1 + "," + b1 + ",0.24)");
                                    refGrad.addColorStop(1.0, "rgba(" + r2 + "," + g2 + "," + b2 + ",0.0)");

                                    for (var i = 0; i < n; i++) {
                                        var idx = ms.vizMirrored
                                            ? Math.floor(Math.abs(i - (n - 1) / 2) / ((n - 1) / 2) * (n - 1))
                                            : i;
                                        var val = Math.max(0.015, Math.min(1.0, bins[idx] || 0));
                                        var bx = padX + i * (barW + gap);
                                        var bh = Math.max(2.5, val * maxBarH);
                                        var br = Math.min(rad, barW * 0.5, bh * 0.5);

                                        ctx.fillStyle = barGrad;
                                        ctx.beginPath();
                                        ctx.roundedRect(bx, baseY - bh, barW, bh, br, br);
                                        ctx.fill();

                                        // Soft mirror or floor reflection
                                        var rh = ms.vizMirrored ? (bh * 0.65) : Math.min(20, bh * 0.24);
                                        if (rh > 1.2) {
                                            var rr = Math.min(rad, barW * 0.5, rh * 0.5);
                                            ctx.fillStyle = refGrad;
                                            ctx.beginPath();
                                            ctx.roundedRect(bx, baseY + 2, barW, rh, rr, rr);
                                            ctx.fill();
                                        }

                                        if (ms.vizPeakCaps) {
                                            var capV = Math.max(val, caps[idx] || 0);
                                            var capH = capV * maxBarH;
                                            if (capH > 6) {
                                                ctx.fillStyle = "rgba(255,255,255,0.78)";
                                                ctx.fillRect(bx, baseY - capH - 4, barW, 1.5);
                                            }
                                        }
                                    }
                                } else if (ms.vizMode === "wave") {
                                    var wPadX = 24;
                                    var wUsableW = w - wPadX * 2;
                                    var cy = stageTop + (stageBottom - stageTop) * 0.54;
                                    var maxAmp = Math.min((stageBottom - stageTop) * 0.42, 74);

                                    // Center hairline
                                    var axisGrad = ctx.createLinearGradient(wPadX, 0, w - wPadX, 0);
                                    axisGrad.addColorStop(0.0, "rgba(255,255,255,0.0)");
                                    axisGrad.addColorStop(0.18, "rgba(255,255,255,0.08)");
                                    axisGrad.addColorStop(0.82, "rgba(255,255,255,0.08)");
                                    axisGrad.addColorStop(1.0, "rgba(255,255,255,0.0)");
                                    ctx.fillStyle = axisGrad;
                                    ctx.fillRect(wPadX, cy, wUsableW, 1);

                                    function buildPts(arr, scaleY, phaseShift) {
                                        var top = [], bot = [];
                                        for (var wi = 0; wi < n; wi++) {
                                            var u = wi / Math.max(1, n - 1);
                                            var env = Math.pow(Math.sin(u * Math.PI), 0.72);
                                            var srcIdx = ms.vizMirrored
                                                ? Math.floor(Math.abs(wi - (n - 1) / 2) / ((n - 1) / 2) * (n - 1))
                                                : wi;
                                            var v = arr[srcIdx] || 0;
                                            var subtleRipple = 0.035 * Math.sin(studioWin.waveTick * 1.4 + u * 8.0 + phaseShift);
                                            var amp = Math.max(1.2, (v + subtleRipple) * maxAmp * scaleY * env);
                                            var px = wPadX + u * wUsableW;
                                            top.push({ x: px, y: cy - amp });
                                            bot.push({ x: px, y: cy + amp * 0.68 });
                                        }
                                        return { top: top, bot: bot };
                                    }

                                    function traceCurve(pts, moveFirst) {
                                        if (moveFirst) ctx.moveTo(pts[0].x, pts[0].y);
                                        for (var t = 1; t < pts.length - 1; t++) {
                                            var mx = (pts[t].x + pts[t + 1].x) * 0.5;
                                            var my = (pts[t].y + pts[t + 1].y) * 0.5;
                                            ctx.quadraticCurveTo(pts[t].x, pts[t].y, mx, my);
                                        }
                                        ctx.lineTo(pts[pts.length - 1].x, pts[pts.length - 1].y);
                                    }

                                    // Layer 1: Delayed silk echo ribbon (depth & liquidity)
                                    var echo = buildPts(trail, 1.12, 1.3);
                                    var echoGrad = ctx.createLinearGradient(0, cy - maxAmp, 0, cy + maxAmp);
                                    echoGrad.addColorStop(0.0, "rgba(" + r2 + "," + g2 + "," + b2 + ",0.30)");
                                    echoGrad.addColorStop(0.5, "rgba(" + r2 + "," + g2 + "," + b2 + ",0.08)");
                                    echoGrad.addColorStop(1.0, "rgba(" + r2 + "," + g2 + "," + b2 + ",0.18)");
                                    ctx.fillStyle = echoGrad;
                                    ctx.beginPath();
                                    traceCurve(echo.top, true);
                                    var echoBotRev = echo.bot.slice().reverse();
                                    traceCurve(echoBotRev, false);
                                    ctx.closePath();
                                    ctx.fill();

                                    // Layer 2: Primary luminous ribbon
                                    var main = buildPts(bins, 1.0, 0.0);
                                    var fillGrad = ctx.createLinearGradient(0, cy - maxAmp, 0, cy + maxAmp);
                                    fillGrad.addColorStop(0.0, "rgba(" + r1 + "," + g1 + "," + b1 + ",0.46)");
                                    fillGrad.addColorStop(0.5, "rgba(" + r1 + "," + g1 + "," + b1 + ",0.12)");
                                    fillGrad.addColorStop(1.0, "rgba(" + r1 + "," + g1 + "," + b1 + ",0.28)");
                                    ctx.fillStyle = fillGrad;
                                    ctx.beginPath();
                                    traceCurve(main.top, true);
                                    var mainBotRev = main.bot.slice().reverse();
                                    traceCurve(mainBotRev, false);
                                    ctx.closePath();
                                    ctx.fill();

                                    // Soft bloom stroke pass (glow without harshness)
                                    ctx.strokeStyle = "rgba(" + r1 + "," + g1 + "," + b1 + ",0.32)";
                                    ctx.lineWidth = 6.0;
                                    ctx.lineCap = "round";
                                    ctx.beginPath();
                                    traceCurve(main.top, true);
                                    ctx.stroke();

                                    // Crisp luminous top edge
                                    var edgeGrad = ctx.createLinearGradient(wPadX, 0, w - wPadX, 0);
                                    edgeGrad.addColorStop(0.0, "rgba(" + r1 + "," + g1 + "," + b1 + ",0.15)");
                                    edgeGrad.addColorStop(0.25, "rgba(" + r1 + "," + g1 + "," + b1 + ",0.92)");
                                    edgeGrad.addColorStop(0.50, "rgba(255,255,255,0.96)");
                                    edgeGrad.addColorStop(0.75, "rgba(" + r1 + "," + g1 + "," + b1 + ",0.92)");
                                    edgeGrad.addColorStop(1.0, "rgba(" + r1 + "," + g1 + "," + b1 + ",0.15)");
                                    ctx.strokeStyle = edgeGrad;
                                    ctx.lineWidth = 2.0;
                                    ctx.beginPath();
                                    traceCurve(main.top, true);
                                    ctx.stroke();

                                    // Lower reflection edge
                                    ctx.strokeStyle = "rgba(" + r1 + "," + g1 + "," + b1 + ",0.38)";
                                    ctx.lineWidth = 1.2;
                                    ctx.beginPath();
                                    traceCurve(main.bot, true);
                                    ctx.stroke();
                                } else if (ms.vizMode === "radial") {
                                    var rcx = w * 0.5;
                                    var rcy = h * 0.40;
                                    var innerR = 66;
                                    var maxSpoke = 64;
                                    var spokes = Math.max(56, n);

                                    // Delicate outer reference ring
                                    ctx.strokeStyle = "rgba(255,255,255,0.06)";
                                    ctx.lineWidth = 1;
                                    ctx.beginPath();
                                    ctx.arc(rcx, rcy, innerR + 6, 0, Math.PI * 2);
                                    ctx.stroke();

                                    // Track progress halo arc
                                    if (studioWin.hasLength) {
                                        var prog = Math.max(0, Math.min(1, studioWin.livePos / studioWin.effectiveLength));
                                        ctx.strokeStyle = "rgba(" + r1 + "," + g1 + "," + b1 + ",0.92)";
                                        ctx.lineWidth = 2.2;
                                        ctx.lineCap = "round";
                                        ctx.beginPath();
                                        ctx.arc(rcx, rcy, innerR + 6, -Math.PI / 2, -Math.PI / 2 + prog * Math.PI * 2);
                                        ctx.stroke();
                                    }

                                    // Soft inner echo crown + crisp radial spectrum rays
                                    for (var ri = 0; ri < spokes; ri++) {
                                        var angle = (ri / spokes) * Math.PI * 2 - Math.PI / 2;
                                        var half = ri <= spokes / 2 ? ri : (spokes - ri);
                                        var binIdx = Math.min(n - 1, Math.floor((half / (spokes / 2)) * (n - 1)));
                                        var rv = Math.max(0.03, bins[binIdx] || 0);
                                        var len = 3 + rv * maxSpoke;

                                        var cosA = Math.cos(angle);
                                        var sinA = Math.sin(angle);
                                        var x0 = rcx + cosA * (innerR + 11);
                                        var y0 = rcy + sinA * (innerR + 11);
                                        var x1 = rcx + cosA * (innerR + 11 + len);
                                        var y1 = rcy + sinA * (innerR + 11 + len);

                                        ctx.strokeStyle = rv > 0.72
                                            ? "rgba(255,255,255,0.92)"
                                            : "rgba(" + r1 + "," + g1 + "," + b1 + "," + (0.34 + rv * 0.64).toFixed(2) + ")";
                                        ctx.lineWidth = 2.4;
                                        ctx.lineCap = "round";
                                        ctx.beginPath();
                                        ctx.moveTo(x0, y0);
                                        ctx.lineTo(x1, y1);
                                        ctx.stroke();

                                        if (ms.vizPeakCaps && (caps[binIdx] || 0) > 0.12) {
                                            var capDist = innerR + 16 + (caps[binIdx] || 0) * maxSpoke;
                                            ctx.fillStyle = "rgba(255,255,255,0.72)";
                                            ctx.beginPath();
                                            ctx.arc(rcx + cosA * capDist, rcy + sinA * capDist, 1.2, 0, Math.PI * 2);
                                            ctx.fill();
                                        }
                                    }
                                }
                            }
                        }

                        // ── RADIAL CENTER DISC (ART OR PRECISION SPINNING VINYL) ──
                        ClippingRectangle {
                            id: radialDisc
                            visible: ms.vizMode === "radial"
                            width: 122
                            height: 122
                            radius: 61
                            x: cardClip.width * 0.5 - 61
                            y: cardClip.height * 0.40 - 61
                            color: "#09090d"
                            scale: 1.0 + studioWin.bassEnergy * 0.045
                            z: 4

                            Image {
                                id: radialArt
                                anchors.fill: parent
                                source: studioWin.artUrl
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: false
                                sourceSize: Qt.size(260, 260)
                                mipmap: true
                            }

                            Item {
                                anchors.fill: parent
                                visible: radialArt.status !== Image.Ready

                                RotationAnimation on rotation {
                                    from: 0; to: 360; duration: 9500; loops: Animation.Infinite
                                    running: ms.open && !ms.closing && ms.vizMode === "radial" && radialArt.status !== Image.Ready
                                    paused: !studioWin.playing
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 61
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: "#18FFFFFF" }
                                        GradientStop { position: 0.44; color: "transparent" }
                                        GradientStop { position: 0.56; color: "#12FFFFFF" }
                                        GradientStop { position: 1.0; color: "transparent" }
                                    }
                                }

                                Repeater {
                                    model: [104, 86, 68, 50]
                                    delegate: Rectangle {
                                        anchors.centerIn: parent
                                        width: modelData; height: modelData; radius: modelData / 2
                                        color: "transparent"
                                        border.width: 1
                                        border.color: index % 2 === 0 ? "#18FFFFFF" : "#0DFFFFFF"
                                    }
                                }

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 34; height: 34; radius: 17
                                    color: studioWin.vizPrimary
                                    border.width: 2; border.color: "#44000000"
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 7; height: 7; radius: 3.5
                                        color: "#09090d"
                                    }
                                }
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: 61
                                color: "transparent"
                                border.width: 1
                                border.color: "#2CFFFFFF"
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ms.openPlayerApp(studioWin.pl)
                            }
                        }

                        // ── FOREGROUND EDITORIAL CHROME ──
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 24
                            anchors.rightMargin: 24
                            anchors.topMargin: 16
                            anchors.bottomMargin: 18
                            spacing: 0
                            z: 6

                            // 1. WHISPER-THIN HEADER (NO PILL SOUP)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                // Active player source + switcher arrows (only if multiple players)
                                Row {
                                    spacing: 7

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 6; height: 6; radius: 3
                                        color: studioWin.playing ? studioWin.vizPrimary : ms.textMuted
                                        Behavior on color { ColorAnimation { duration: 200 } }
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: studioWin.statusFlash !== "" ? studioWin.statusFlash : studioWin.sourceLabel
                                        color: studioWin.statusFlash !== "" ? studioWin.vizPrimary : (srcMa.containsMouse ? ms.textPrimary : ms.textMuted)
                                        font.family: ms.monoFont
                                        font.pixelSize: 10
                                        font.bold: true
                                        font.letterSpacing: 1.1

                                        MouseArea {
                                            id: srcMa
                                            anchors.fill: parent
                                            anchors.margins: -4
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (ms.validPlayers.length > 1) {
                                                    ms.playerIndex = (ms.playerIndex + 1) % ms.validPlayers.length;
                                                    studioWin.flash(studioWin.sourceLabel);
                                                } else {
                                                    ms.openPlayerApp(studioWin.pl);
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        visible: ms.validPlayers.length > 1 && studioWin.statusFlash === ""
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: (ms.playerIndex + 1) + "/" + ms.validPlayers.length
                                        color: "#55FFFFFF"
                                        font.family: ms.monoFont
                                        font.pixelSize: 9
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                // Minimal typographic visualizer mode switcher (no bordered pill boxes)
                                Row {
                                    spacing: 14

                                    Repeater {
                                        model: [
                                            { id: "bars",   label: "BARS" },
                                            { id: "wave",   label: "WAVE" },
                                            { id: "radial", label: "RADIAL" }
                                        ]

                                        delegate: Item {
                                            readonly property bool active: ms.vizMode === modelData.id
                                            width: modeLbl.implicitWidth
                                            height: 22

                                            Text {
                                                id: modeLbl
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: modelData.label
                                                color: active ? ms.textPrimary : (modeMa.containsMouse ? ms.textSub : ms.textMuted)
                                                font.family: ms.monoFont
                                                font.pixelSize: 10
                                                font.bold: active
                                                font.letterSpacing: 0.9
                                                Behavior on color { ColorAnimation { duration: 140 } }
                                            }

                                            Rectangle {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                anchors.bottom: parent.bottom
                                                width: active ? parent.width : 0
                                                height: 1.5
                                                radius: 1
                                                color: studioWin.vizPrimary
                                                Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutExpo } }
                                            }

                                            MouseArea {
                                                id: modeMa
                                                anchors.fill: parent
                                                anchors.margins: -4
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: ms.setMode(modelData.id)
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 1
                                    Layout.preferredHeight: 12
                                    color: "#1AFFFFFF"
                                }

                                // Minimal quiet utility icons: Color dot · Output drawer · Tuning drawer
                                Row {
                                    spacing: 12

                                    // Color source dot (Theme vs Album Art)
                                    Item {
                                        width: 18; height: 22
                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 10; height: 10; radius: 5
                                            color: studioWin.vizPrimary
                                            border.width: ms.colorSource === "art" ? 2 : 1
                                            border.color: ms.colorSource === "art" ? "#ffffff" : "#55FFFFFF"
                                            scale: colDotMa.containsMouse ? 1.2 : 1.0
                                            Behavior on scale { NumberAnimation { duration: 130 } }
                                        }
                                        MouseArea {
                                            id: colDotMa
                                            anchors.fill: parent
                                            anchors.margins: -3
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                ms.toggleColorSource();
                                                studioWin.flash(ms.colorSource === "art" ? "ALBUM COLOR" : "THEME COLOR");
                                            }
                                        }
                                    }

                                    // Audio Output Switcher drawer toggle
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: ms.sinkIcon(studioWin.activeSink, studioWin.sinkMuted, Math.round(studioWin.sinkVol * 100))
                                        color: ms.activeDrawer === "audio" ? studioWin.vizPrimary : (audIconMa.containsMouse ? ms.textPrimary : ms.textMuted)
                                        font.family: ms.monoFont
                                        font.pixelSize: 14
                                        Behavior on color { ColorAnimation { duration: 130 } }

                                        MouseArea {
                                            id: audIconMa
                                            anchors.fill: parent
                                            anchors.margins: -4
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ms.toggleDrawer("audio")
                                        }
                                    }

                                    // Visualizer Tuning drawer toggle
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "󰒓"
                                        color: ms.activeDrawer === "tuning" ? studioWin.vizPrimary : (tunIconMa.containsMouse ? ms.textPrimary : ms.textMuted)
                                        font.family: ms.monoFont
                                        font.pixelSize: 14
                                        Behavior on color { ColorAnimation { duration: 130 } }

                                        MouseArea {
                                            id: tunIconMa
                                            anchors.fill: parent
                                            anchors.margins: -4
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ms.toggleDrawer("tuning")
                                        }
                                    }
                                }
                            }

                            // 2. TRACK IDENTITY BLOCK (BARS / WAVE MODE)
                            RowLayout {
                                visible: ms.vizMode !== "radial"
                                Layout.fillWidth: true
                                Layout.topMargin: 16
                                spacing: 18

                                // Crisp 84px Cover Art OR Precision Spinning Vinyl + Tonearm
                                Item {
                                    Layout.preferredWidth: 84
                                    Layout.preferredHeight: 84

                                    ClippingRectangle {
                                        anchors.fill: parent
                                        visible: heroArt.status === Image.Ready
                                        radius: ms.artRadius
                                        color: "#09090d"

                                        Image {
                                            id: heroArt
                                            anchors.fill: parent
                                            source: studioWin.artUrl
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            cache: false
                                            sourceSize: Qt.size(220, 220)
                                            mipmap: true
                                            scale: artClickMa.containsMouse ? 1.06 : 1.0
                                            Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutExpo } }
                                        }

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: ms.artRadius
                                            color: "transparent"
                                            border.width: 1
                                            border.color: "#22FFFFFF"
                                        }
                                    }

                                    // Precision Spinning Vinyl + Tonearm (no box around it!)
                                    Item {
                                        anchors.fill: parent
                                        visible: heroArt.status !== Image.Ready

                                        Rectangle {
                                            id: vinylDisc
                                            width: 78; height: 78; radius: 39
                                            anchors.verticalCenter: parent.verticalCenter
                                            x: 0
                                            color: "#0b0b0f"
                                            border.width: 1
                                            border.color: "#26FFFFFF"

                                            RotationAnimation on rotation {
                                                from: 0; to: 360; duration: 9200; loops: Animation.Infinite
                                                running: ms.open && !ms.closing && heroArt.status !== Image.Ready && ms.vizMode !== "radial"
                                                paused: !studioWin.playing
                                            }

                                            Rectangle {
                                                anchors.fill: parent; radius: 39
                                                gradient: Gradient {
                                                    GradientStop { position: 0.0; color: "#1AFFFFFF" }
                                                    GradientStop { position: 0.45; color: "transparent" }
                                                    GradientStop { position: 0.55; color: "#14FFFFFF" }
                                                    GradientStop { position: 1.0; color: "transparent" }
                                                }
                                            }

                                            Repeater {
                                                model: [66, 54, 42]
                                                delegate: Rectangle {
                                                    anchors.centerIn: parent
                                                    width: modelData; height: modelData; radius: modelData / 2
                                                    color: "transparent"
                                                    border.width: 1
                                                    border.color: index % 2 === 0 ? "#18FFFFFF" : "#0DFFFFFF"
                                                }
                                            }

                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 24; height: 24; radius: 12
                                                color: studioWin.vizPrimary
                                                border.width: 1.5; border.color: "#44000000"
                                                Rectangle {
                                                    anchors.centerIn: parent
                                                    width: 5; height: 5; radius: 2.5
                                                    color: "#09090d"
                                                }
                                            }
                                        }

                                        // Pivoting Tonearm
                                        Item {
                                            width: 10; height: 10
                                            x: 73; y: 4
                                            rotation: studioWin.playing ? 22 : 4
                                            transformOrigin: Item.Center
                                            Behavior on rotation { NumberAnimation { duration: 440; easing.type: Easing.OutExpo } }

                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 9; height: 9; radius: 4.5
                                                color: "#1b1b22"
                                                border.width: 1; border.color: "#38FFFFFF"
                                            }
                                            Rectangle {
                                                x: 4; y: 5; width: 1.5; height: 42; radius: 1
                                                color: "#99FFFFFF"
                                            }
                                            Rectangle {
                                                x: 2; y: 44; width: 5.5; height: 9; radius: 1.5
                                                rotation: 12
                                                color: studioWin.playing ? studioWin.vizPrimary : ms.textMuted
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: artClickMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: ms.openPlayerApp(studioWin.pl)
                                    }
                                }

                                // Editorial Track Title & Subtitle
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 4

                                    Text {
                                        Layout.fillWidth: true
                                        text: studioWin.displayTitle
                                        color: titleClickMa.containsMouse ? studioWin.vizPrimary : ms.textPrimary
                                        font.family: ms.uiFont
                                        font.pixelSize: 20
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                        Behavior on color { ColorAnimation { duration: 140 } }

                                        MouseArea {
                                            id: titleClickMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ms.openPlayerApp(studioWin.pl)
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        visible: studioWin.subtitleText !== ""
                                        text: studioWin.subtitleText
                                        color: ms.textSub
                                        font.family: ms.uiFont
                                        font.pixelSize: 13
                                        elide: Text.ElideRight
                                    }

                                    // Quiet active output device link
                                    Text {
                                        visible: studioWin.activeSink !== null
                                        Layout.fillWidth: true
                                        Layout.topMargin: 2
                                        text: ms.sinkIcon(studioWin.activeSink, studioWin.sinkMuted, Math.round(studioWin.sinkVol * 100)) + "  " + ms.cleanAudioLabel(studioWin.activeSink)
                                        color: outLinkMa.containsMouse ? studioWin.vizPrimary : ms.textMuted
                                        font.family: ms.monoFont
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                        Behavior on color { ColorAnimation { duration: 130 } }

                                        MouseArea {
                                            id: outLinkMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ms.toggleDrawer("audio")
                                        }
                                    }
                                }
                            }

                            // 3. OPEN VISUALIZER AIRSPACE (CANVAS RENDERS FULL-BLEED BEHIND THIS)
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                // Radial mode title block cleanly anchored below the disc
                                ColumnLayout {
                                    visible: ms.vizMode === "radial"
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 8
                                    spacing: 3

                                    Text {
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        text: studioWin.displayTitle
                                        color: ms.textPrimary
                                        font.family: ms.uiFont
                                        font.pixelSize: 17
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        visible: studioWin.subtitleText !== ""
                                        text: studioWin.subtitleText
                                        color: ms.textMuted
                                        font.family: ms.uiFont
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            // 4. INTERACTIVE SEEK TIMELINE (ONLY WHEN TRACK LENGTH IS KNOWN — ZERO DEAD LIVE BAR)
                            ColumnLayout {
                                visible: studioWin.hasLength
                                Layout.fillWidth: true
                                Layout.bottomMargin: 10
                                spacing: 4

                                Item {
                                    id: seekTrackWrap
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 16

                                    readonly property real frac: {
                                        if (!studioWin.hasLength) return 0;
                                        if (studioWin.seeking) return studioWin.dragFrac;
                                        return Math.max(0, Math.min(1, studioWin.livePos / studioWin.effectiveLength));
                                    }

                                    Rectangle {
                                        id: seekTip
                                        readonly property bool active: studioWin.canSeek && (seekMa.containsMouse || studioWin.seeking)
                                        readonly property real tFrac: studioWin.seeking ? studioWin.dragFrac : studioWin.hoverSeekFrac
                                        visible: opacity > 0.01
                                        opacity: active ? 1.0 : 0.0
                                        y: active ? -20 : -14
                                        x: Math.max(0, Math.min(parent.width - width, parent.width * tFrac - width / 2))
                                        width: seekTipTxt.implicitWidth + 12
                                        height: 18
                                        radius: ms.isSumi ? 2 : 6
                                        color: ms.drawerBg
                                        border.width: 1
                                        border.color: ms.borderColor
                                        z: 10
                                        Behavior on opacity { NumberAnimation { duration: 100 } }
                                        Behavior on y { NumberAnimation { duration: 140; easing.type: Easing.OutExpo } }

                                        Text {
                                            id: seekTipTxt
                                            anchors.centerIn: parent
                                            text: studioWin.hasLength ? ms.formatDuration(seekTip.tFrac * studioWin.effectiveLength) : "0:00"
                                            color: ms.textPrimary
                                            font.family: ms.monoFont
                                            font.pixelSize: 9
                                            font.bold: true
                                        }
                                    }

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: (seekMa.containsMouse || studioWin.seeking) ? 5 : 3
                                        radius: height / 2
                                        color: "#1CFFFFFF"
                                        Behavior on height { NumberAnimation { duration: 110 } }

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            width: Math.max(0, Math.min(parent.width, parent.width * seekTrackWrap.frac))
                                            radius: parent.radius
                                            color: studioWin.vizPrimary
                                            Behavior on color { ColorAnimation { duration: 240 } }
                                        }
                                    }

                                    MouseArea {
                                        id: seekMa
                                        anchors.fill: parent
                                        enabled: studioWin.canSeek
                                        hoverEnabled: true
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                                        function fracAt(mx) { return Math.max(0, Math.min(1, mx / Math.max(1, width))); }
                                        onPressed: function(ev) { studioWin.seeking = true; studioWin.dragFrac = fracAt(ev.x); }
                                        onPositionChanged: function(ev) {
                                            var f = fracAt(ev.x);
                                            studioWin.hoverSeekFrac = f;
                                            if (pressed) studioWin.dragFrac = f;
                                        }
                                        onReleased: function(ev) {
                                            studioWin.dragFrac = fracAt(ev.x);
                                            studioWin.seekTo(studioWin.dragFrac * studioWin.effectiveLength);
                                            studioWin.seeking = false;
                                        }
                                        onCanceled: studioWin.seeking = false
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: ms.formatDuration(studioWin.seeking ? (studioWin.dragFrac * studioWin.effectiveLength) : studioWin.livePos)
                                        color: studioWin.seeking ? studioWin.vizPrimary : ms.textMuted
                                        font.family: ms.monoFont
                                        font.pixelSize: 10
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: ms.formatDuration(studioWin.effectiveLength)
                                        color: ms.textMuted
                                        font.family: ms.monoFont
                                        font.pixelSize: 10
                                    }
                                }
                            }

                            // 5. UNIFIED HARDWARE TRANSPORT & VOLUME ROW (CLEAN, ZERO BOXES, ZERO OVERFLOW)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                // Left utilities: Shuffle + Loop (or -10s / +10s)
                                RowLayout {
                                    Layout.preferredWidth: 165
                                    spacing: 4

                                    Rectangle {
                                        readonly property bool useShuffle: studioWin.pl !== null && studioWin.pl.shuffleSupported
                                        readonly property bool active: useShuffle && studioWin.pl.shuffle
                                        visible: useShuffle || studioWin.canRelativeSeek
                                        Layout.preferredWidth: 32; Layout.preferredHeight: 32
                                        radius: ms.btnRadius
                                        color: shufMa.containsMouse ? "#16FFFFFF" : "transparent"

                                        Text {
                                            anchors.centerIn: parent
                                            text: parent.useShuffle ? "󰒟" : "󰒫"
                                            color: parent.active ? studioWin.vizPrimary : (shufMa.containsMouse ? ms.textPrimary : ms.textMuted)
                                            font.family: ms.monoFont
                                            font.pixelSize: 14
                                        }

                                        MouseArea {
                                            id: shufMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (!studioWin.pl) return;
                                                if (parent.useShuffle) {
                                                    studioWin.pl.shuffle = !studioWin.pl.shuffle;
                                                    studioWin.flash(studioWin.pl.shuffle ? "SHUFFLE ON" : "SHUFFLE OFF");
                                                } else studioWin.seekBy(-10);
                                            }
                                        }
                                    }

                                    Rectangle {
                                        readonly property bool useLoop: studioWin.pl !== null && studioWin.pl.loopSupported
                                        readonly property bool active: useLoop && studioWin.pl.loopState !== MprisLoopState.None
                                        visible: useLoop || studioWin.canRelativeSeek
                                        Layout.preferredWidth: 32; Layout.preferredHeight: 32
                                        radius: ms.btnRadius
                                        color: loopMa.containsMouse ? "#16FFFFFF" : "transparent"

                                        Text {
                                            anchors.centerIn: parent
                                            text: !parent.useLoop ? "󰒬" : (studioWin.pl && studioWin.pl.loopState === MprisLoopState.Track ? "󰑘" : "󰑖")
                                            color: parent.active ? studioWin.vizPrimary : (loopMa.containsMouse ? ms.textPrimary : ms.textMuted)
                                            font.family: ms.monoFont
                                            font.pixelSize: 14
                                        }

                                        MouseArea {
                                            id: loopMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (!studioWin.pl) return;
                                                if (parent.useLoop) {
                                                    ms.cycleLoop(studioWin.pl);
                                                    var st = studioWin.pl.loopState;
                                                    studioWin.flash(st === MprisLoopState.Track ? "LOOP ONE" : (st === MprisLoopState.Playlist ? "LOOP ALL" : "LOOP OFF"));
                                                } else studioWin.seekBy(10);
                                            }
                                        }
                                    }

                                    Item { Layout.fillWidth: true }
                                }

                                Item { Layout.fillWidth: true }

                                // Center Transport Cluster
                                RowLayout {
                                    spacing: 10

                                    Rectangle {
                                        readonly property bool canPrev: studioWin.pl !== null && studioWin.pl.canGoPrevious
                                        Layout.preferredWidth: 36; Layout.preferredHeight: 36
                                        radius: ms.btnRadius
                                        color: (canPrev && prevMa.containsMouse) ? "#16FFFFFF" : "transparent"
                                        opacity: canPrev ? 1.0 : 0.28
                                        scale: prevMa.pressed ? 0.90 : 1.0
                                        Behavior on scale { NumberAnimation { duration: 100 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰒮"
                                            color: prevMa.containsMouse ? ms.textPrimary : ms.textSub
                                            font.family: ms.monoFont
                                            font.pixelSize: 19
                                        }

                                        MouseArea {
                                            id: prevMa
                                            anchors.fill: parent
                                            enabled: parent.canPrev
                                            hoverEnabled: true
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: if (studioWin.pl) studioWin.pl.previous()
                                        }
                                    }

                                    // Hero Play / Pause
                                    Rectangle {
                                        readonly property bool canToggle: studioWin.pl !== null && (studioWin.pl.canTogglePlaying || studioWin.pl.canPlay || studioWin.pl.canPause)
                                        Layout.preferredWidth: 54; Layout.preferredHeight: 38
                                        radius: ms.isSumi ? 3 : 19
                                        color: studioWin.vizPrimary
                                        opacity: canToggle ? 1.0 : 0.35
                                        scale: playMa.pressed ? 0.92 : (playMa.containsMouse ? 1.05 : 1.0)
                                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                                        Behavior on color { ColorAnimation { duration: 240 } }

                                        Text {
                                            anchors.centerIn: parent
                                            anchors.horizontalCenterOffset: studioWin.playing ? 0 : 1
                                            text: studioWin.playing ? "󰏤" : "󰐊"
                                            color: ms.fgOnAccent
                                            font.family: ms.monoFont
                                            font.pixelSize: 18
                                        }

                                        MouseArea {
                                            id: playMa
                                            anchors.fill: parent
                                            enabled: parent.canToggle
                                            hoverEnabled: true
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: if (studioWin.pl) studioWin.pl.togglePlaying()
                                        }
                                    }

                                    Rectangle {
                                        readonly property bool canNext: studioWin.pl !== null && studioWin.pl.canGoNext
                                        Layout.preferredWidth: 36; Layout.preferredHeight: 36
                                        radius: ms.btnRadius
                                        color: (canNext && nextMa.containsMouse) ? "#16FFFFFF" : "transparent"
                                        opacity: canNext ? 1.0 : 0.28
                                        scale: nextMa.pressed ? 0.90 : 1.0
                                        Behavior on scale { NumberAnimation { duration: 100 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰒭"
                                            color: nextMa.containsMouse ? ms.textPrimary : ms.textSub
                                            font.family: ms.monoFont
                                            font.pixelSize: 19
                                        }

                                        MouseArea {
                                            id: nextMa
                                            anchors.fill: parent
                                            enabled: parent.canNext
                                            hoverEnabled: true
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: if (studioWin.pl) studioWin.pl.next()
                                        }
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                // Right: Sleek Inline Volume Fader (balanced width with left utilities)
                                RowLayout {
                                    Layout.preferredWidth: 165
                                    spacing: 8

                                    Text {
                                        text: studioWin.sinkMuted || studioWin.sinkVol <= 0.005 ? "󰝟" : (studioWin.sinkVol < 0.45 ? "󰖀" : "󰕾")
                                        color: studioWin.sinkMuted ? "#dc2626" : (volIconMa.containsMouse ? studioWin.vizPrimary : ms.textMuted)
                                        font.family: ms.monoFont
                                        font.pixelSize: 14

                                        MouseArea {
                                            id: volIconMa
                                            anchors.fill: parent
                                            anchors.margins: -4
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: studioWin.toggleMute()
                                        }
                                    }

                                    PrecisionFader {
                                        Layout.fillWidth: true
                                        value: studioWin.sinkVol
                                        muted: studioWin.sinkMuted
                                        accentColor: studioWin.vizPrimary
                                        railHeight: 3
                                        notchHeight: 12
                                        onMoved: function(v) {
                                            if (studioWin.activeSink) ms.setNodeVol(studioWin.activeSink, v);
                                        }
                                    }

                                    Text {
                                        Layout.preferredWidth: 30
                                        horizontalAlignment: Text.AlignRight
                                        text: studioWin.sinkMuted ? "0%" : (Math.round(studioWin.sinkVol * 100) + "%")
                                        color: studioWin.sinkMuted ? "#dc2626" : ms.textMuted
                                        font.family: ms.monoFont
                                        font.pixelSize: 10
                                    }
                                }
                            }
                        }

                        // ── ON-DEMAND SLIDE-OVER DRAWER (AUDIO OUTPUTS / VISUALIZER TUNING) ──
                        Rectangle {
                            id: slideDrawer
                            readonly property bool shown: ms.activeDrawer === "audio" || ms.activeDrawer === "tuning"
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            width: 292
                            opacity: shown ? 1.0 : 0.0
                            visible: opacity > 0.01
                            color: ms.drawerBg
                            z: 18

                            transform: Translate {
                                x: slideDrawer.shown ? 0 : slideDrawer.width
                                Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutExpo } }
                            }
                            Behavior on opacity { NumberAnimation { duration: 170 } }

                            // Left hairline divider
                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: 1
                                color: "#1AFFFFFF"
                            }

                            MouseArea { anchors.fill: parent }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 18
                                spacing: 14

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: ms.activeDrawer === "audio" ? "AUDIO OUTPUT" : "VISUALIZER"
                                        color: ms.textPrimary
                                        font.family: ms.monoFont
                                        font.pixelSize: 11
                                        font.bold: true
                                        font.letterSpacing: 1.1
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: "󰅖"
                                        color: drCloseMa.containsMouse ? ms.textPrimary : ms.textMuted
                                        font.family: ms.monoFont
                                        font.pixelSize: 13
                                        MouseArea {
                                            id: drCloseMa
                                            anchors.fill: parent
                                            anchors.margins: -5
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ms.activeDrawer = "none"
                                        }
                                    }
                                }

                                // ── AUDIO DRAWER CONTENT ──
                                Flickable {
                                    id: audioDrawerFlick
                                    visible: ms.activeDrawer === "audio"
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    contentWidth: width
                                    contentHeight: audioDrawerCol.implicitHeight + 8
                                    clip: true

                                    ColumnLayout {
                                        id: audioDrawerCol
                                        width: audioDrawerFlick.width - 8
                                        spacing: 12

                                        // Output Devices
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Repeater {
                                                model: studioWin.sinks

                                                delegate: Rectangle {
                                                    readonly property bool isDefault: studioWin.activeSink && modelData && studioWin.activeSink.id === modelData.id
                                                    readonly property int pct: Math.round(ms.safeNodeVol(modelData) * 100)
                                                    readonly property bool isMuted: modelData && modelData.audio ? modelData.audio.muted : false

                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 42
                                                    radius: ms.btnRadius
                                                    color: isDefault
                                                        ? Qt.rgba(studioWin.vizPrimary.r, studioWin.vizPrimary.g, studioWin.vizPrimary.b, 0.16)
                                                        : (sinkItemMa.containsMouse ? "#12FFFFFF" : "transparent")
                                                    border.width: isDefault ? 1 : 0
                                                    border.color: studioWin.vizPrimary

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 10
                                                        anchors.rightMargin: 10
                                                        spacing: 9

                                                        Text {
                                                            text: ms.sinkIcon(modelData, isMuted, pct)
                                                            color: isDefault ? studioWin.vizPrimary : ms.textSub
                                                            font.family: ms.monoFont
                                                            font.pixelSize: 14
                                                        }

                                                        ColumnLayout {
                                                            Layout.fillWidth: true
                                                            spacing: 1
                                                            Text {
                                                                Layout.fillWidth: true
                                                                text: ms.cleanAudioLabel(modelData)
                                                                color: isDefault ? ms.textPrimary : ms.textSub
                                                                font.family: ms.uiFont
                                                                font.pixelSize: 12
                                                                font.weight: isDefault ? Font.DemiBold : Font.Normal
                                                                elide: Text.ElideRight
                                                            }
                                                            Text {
                                                                text: ms.audioDeviceKind(modelData) + (isDefault ? " · Active" : "")
                                                                color: isDefault ? studioWin.vizPrimary : ms.textMuted
                                                                font.family: ms.monoFont
                                                                font.pixelSize: 9
                                                            }
                                                        }

                                                        Text {
                                                            text: isMuted ? "MUTE" : (pct + "%")
                                                            color: isMuted ? "#dc2626" : ms.textMuted
                                                            font.family: ms.monoFont
                                                            font.pixelSize: 10
                                                        }
                                                    }

                                                    MouseArea {
                                                        id: sinkItemMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            Pipewire.preferredDefaultAudioSink = modelData;
                                                            studioWin.flash(ms.cleanAudioLabel(modelData).toUpperCase());
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        // Player Volume (if MPRIS exposes separate slider)
                                        ColumnLayout {
                                            visible: studioWin.hasPlayerVolume
                                            Layout.fillWidth: true
                                            spacing: 6

                                            RowLayout {
                                                Layout.fillWidth: true
                                                Text {
                                                    text: "PLAYER VOLUME"
                                                    color: ms.textMuted
                                                    font.family: ms.monoFont
                                                    font.pixelSize: 9
                                                    font.bold: true
                                                    font.letterSpacing: 0.9
                                                }
                                                Item { Layout.fillWidth: true }
                                                Text {
                                                    text: Math.round(studioWin.safePlayerVol * 100) + "%"
                                                    color: studioWin.vizPrimary
                                                    font.family: ms.monoFont
                                                    font.pixelSize: 10
                                                }
                                            }

                                            PrecisionFader {
                                                Layout.fillWidth: true
                                                value: studioWin.safePlayerVol
                                                accentColor: studioWin.vizPrimary
                                                onMoved: function(v) { if (studioWin.pl) studioWin.pl.volume = v; }
                                            }
                                        }

                                        // App Stream Mixer
                                        ColumnLayout {
                                            visible: studioWin.appStreams.length > 0
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Text {
                                                text: "APPS"
                                                color: ms.textMuted
                                                font.family: ms.monoFont
                                                font.pixelSize: 9
                                                font.bold: true
                                                font.letterSpacing: 0.9
                                            }

                                            Repeater {
                                                model: studioWin.appStreams

                                                delegate: ColumnLayout {
                                                    readonly property real vol: ms.safeNodeVol(modelData)
                                                    readonly property bool isMuted: modelData && modelData.audio ? modelData.audio.muted : false
                                                    Layout.fillWidth: true
                                                    spacing: 3

                                                    RowLayout {
                                                        Layout.fillWidth: true
                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: ms.appTitle(modelData)
                                                            color: ms.textSub
                                                            font.family: ms.uiFont
                                                            font.pixelSize: 11
                                                            elide: Text.ElideRight
                                                        }
                                                        Text {
                                                            text: isMuted ? "MUTE" : (Math.round(vol * 100) + "%")
                                                            color: isMuted ? "#dc2626" : ms.textMuted
                                                            font.family: ms.monoFont
                                                            font.pixelSize: 10
                                                            MouseArea {
                                                                anchors.fill: parent
                                                                anchors.margins: -4
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: if (modelData && modelData.audio) modelData.audio.muted = !modelData.audio.muted
                                                            }
                                                        }
                                                    }

                                                    PrecisionFader {
                                                        Layout.fillWidth: true
                                                        value: vol
                                                        muted: isMuted
                                                        accentColor: studioWin.vizPrimary
                                                        railHeight: 3
                                                        notchHeight: 10
                                                        onMoved: function(v) { ms.setNodeVol(modelData, v); }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    SlimScrollBar { target: audioDrawerFlick }
                                }

                                // ── TUNING DRAWER CONTENT ──
                                Flickable {
                                    id: tuningDrawerFlick
                                    visible: ms.activeDrawer === "tuning"
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    contentWidth: width
                                    contentHeight: tuningDrawerCol.implicitHeight + 8
                                    clip: true

                                    ColumnLayout {
                                        id: tuningDrawerCol
                                        width: tuningDrawerFlick.width - 8
                                        spacing: 14

                                        // Response smoothing
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            Text {
                                                text: "RESPONSE"
                                                color: ms.textMuted
                                                font.family: ms.monoFont
                                                font.pixelSize: 9
                                                font.bold: true
                                                font.letterSpacing: 0.9
                                            }
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6
                                                Repeater {
                                                    model: [
                                                        { id: "snappy", label: "SNAPPY" },
                                                        { id: "silky",  label: "SILKY" },
                                                        { id: "dreamy", label: "DREAMY" }
                                                    ]
                                                    delegate: Rectangle {
                                                        readonly property bool active: ms.smoothPreset === modelData.id
                                                        Layout.fillWidth: true
                                                        Layout.preferredHeight: 28
                                                        radius: ms.btnRadius
                                                        color: active ? Qt.rgba(studioWin.vizPrimary.r, studioWin.vizPrimary.g, studioWin.vizPrimary.b, 0.22) : (smBtnMa.containsMouse ? "#14FFFFFF" : "#0AFFFFFF")
                                                        border.width: active ? 1 : 0
                                                        border.color: studioWin.vizPrimary

                                                        Text {
                                                            anchors.centerIn: parent
                                                            text: modelData.label
                                                            color: active ? ms.textPrimary : ms.textSub
                                                            font.family: ms.monoFont
                                                            font.pixelSize: 9
                                                            font.bold: active
                                                        }

                                                        MouseArea {
                                                            id: smBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                            onClicked: ms.setSmoothPreset(modelData.id)
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        // Gain fader
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 5
                                            RowLayout {
                                                Layout.fillWidth: true
                                                Text {
                                                    text: "SENSITIVITY"
                                                    color: ms.textMuted
                                                    font.family: ms.monoFont
                                                    font.pixelSize: 9
                                                    font.bold: true
                                                    font.letterSpacing: 0.9
                                                }
                                                Item { Layout.fillWidth: true }
                                                Text {
                                                    text: ms.vizGain.toFixed(2) + "×"
                                                    color: studioWin.vizPrimary
                                                    font.family: ms.monoFont
                                                    font.pixelSize: 10
                                                }
                                            }
                                            PrecisionFader {
                                                Layout.fillWidth: true
                                                value: (ms.vizGain - 0.5) / 1.5
                                                accentColor: studioWin.vizPrimary
                                                onMoved: function(v) { ms.setGain(0.5 + v * 1.5); }
                                            }
                                        }

                                        // Density
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            Text {
                                                text: "DENSITY"
                                                color: ms.textMuted
                                                font.family: ms.monoFont
                                                font.pixelSize: 9
                                                font.bold: true
                                                font.letterSpacing: 0.9
                                            }
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6
                                                Repeater {
                                                    model: [32, 48, 64]
                                                    delegate: Rectangle {
                                                        readonly property bool active: ms.vizDensity === modelData
                                                        Layout.fillWidth: true
                                                        Layout.preferredHeight: 28
                                                        radius: ms.btnRadius
                                                        color: active ? Qt.rgba(studioWin.vizPrimary.r, studioWin.vizPrimary.g, studioWin.vizPrimary.b, 0.22) : (dnBtnMa.containsMouse ? "#14FFFFFF" : "#0AFFFFFF")
                                                        border.width: active ? 1 : 0
                                                        border.color: studioWin.vizPrimary

                                                        Text {
                                                            anchors.centerIn: parent
                                                            text: String(modelData)
                                                            color: active ? ms.textPrimary : ms.textSub
                                                            font.family: ms.monoFont
                                                            font.pixelSize: 10
                                                            font.bold: active
                                                        }

                                                        MouseArea {
                                                            id: dnBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                            onClicked: ms.setDensity(modelData)
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        // Color Source
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            Text {
                                                text: "PALETTE"
                                                color: ms.textMuted
                                                font.family: ms.monoFont
                                                font.pixelSize: 9
                                                font.bold: true
                                                font.letterSpacing: 0.9
                                            }
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6
                                                Repeater {
                                                    model: [
                                                        { id: "theme", label: "THEME" },
                                                        { id: "art",   label: "ALBUM ART" }
                                                    ]
                                                    delegate: Rectangle {
                                                        readonly property bool active: ms.colorSource === modelData.id
                                                        readonly property color swatch: modelData.id === "art"
                                                            ? (studioWin.hasArtPalette ? studioWin.artAccent : ms.accentColor)
                                                            : ms.accentColor
                                                        Layout.fillWidth: true
                                                        Layout.preferredHeight: 30
                                                        radius: ms.btnRadius
                                                        color: active ? Qt.rgba(studioWin.vizPrimary.r, studioWin.vizPrimary.g, studioWin.vizPrimary.b, 0.20) : (csBtnMa.containsMouse ? "#14FFFFFF" : "#0AFFFFFF")
                                                        border.width: active ? 1 : 0
                                                        border.color: studioWin.vizPrimary

                                                        Row {
                                                            anchors.centerIn: parent
                                                            spacing: 6
                                                            Rectangle {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                width: 8; height: 8; radius: 4
                                                                color: swatch
                                                            }
                                                            Text {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                text: modelData.label
                                                                color: active ? ms.textPrimary : ms.textSub
                                                                font.family: ms.monoFont
                                                                font.pixelSize: 9
                                                                font.bold: active
                                                            }
                                                        }

                                                        MouseArea {
                                                            id: csBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                            onClicked: { ms.colorSource = modelData.id; ms.savePrefs(); }
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        // Toggles
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 8
                                            Repeater {
                                                model: [
                                                    { key: "mirror", label: "Center Mirror" },
                                                    { key: "peaks",  label: "Peak Caps" }
                                                ]
                                                delegate: RowLayout {
                                                    readonly property bool isOn: modelData.key === "mirror" ? ms.vizMirrored : ms.vizPeakCaps
                                                    Layout.fillWidth: true

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.label
                                                        color: ms.textSub
                                                        font.family: ms.uiFont
                                                        font.pixelSize: 12
                                                    }

                                                    Rectangle {
                                                        Layout.preferredWidth: 30; Layout.preferredHeight: 16; radius: 8
                                                        color: isOn ? studioWin.vizPrimary : "#24FFFFFF"
                                                        Behavior on color { ColorAnimation { duration: 140 } }

                                                        Rectangle {
                                                            width: 12; height: 12; radius: 6
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            x: isOn ? 16 : 2
                                                            color: "#ffffff"
                                                            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                                        }

                                                        MouseArea {
                                                            anchors.fill: parent
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                if (modelData.key === "mirror") ms.toggleMirrored();
                                                                else ms.togglePeakCaps();
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        // Subtle engine readout
                                        Text {
                                            visible: studioWin.cavaMissing
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "cava not installed — run sudo pacman -S cava for PipeWire FFT"
                                            color: "#f59e0b"
                                            font.family: ms.monoFont
                                            font.pixelSize: 9
                                        }
                                    }

                                    SlimScrollBar { target: tuningDrawerFlick }
                                }
                            }
                        }

                        // ── KEYBOARD SHORTCUTS OVERLAY (? KEY ONLY) ──
                        Rectangle {
                            anchors.fill: parent
                            visible: opacity > 0.01
                            opacity: ms.activeDrawer === "shortcuts" ? 1.0 : 0.0
                            color: "#DF06060A"
                            z: 24
                            Behavior on opacity { NumberAnimation { duration: 140 } }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: ms.activeDrawer = "none"
                            }

                            ColumnLayout {
                                anchors.centerIn: parent
                                width: Math.min(parent.width - 64, 460)
                                spacing: 14

                                Text {
                                    text: "SHORTCUTS"
                                    color: ms.textPrimary
                                    font.family: ms.monoFont
                                    font.pixelSize: 11
                                    font.bold: true
                                    font.letterSpacing: 1.4
                                }

                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 2
                                    columnSpacing: 22
                                    rowSpacing: 9

                                    Repeater {
                                        model: [
                                            { k: "Space", d: "Play / Pause" },
                                            { k: "← / →", d: "Seek ±5s (Shift ±15s)" },
                                            { k: "↑ / ↓", d: "Volume ±5%" },
                                            { k: "M",     d: "Mute / Unmute" },
                                            { k: "N / P", d: "Next / Previous" },
                                            { k: "V",     d: "Bars / Wave / Radial" },
                                            { k: "C",     d: "Theme / Album Color" },
                                            { k: "[ / ]", d: "Sensitivity Gain" },
                                            { k: "A",     d: "Audio Outputs" },
                                            { k: "T",     d: "Visualizer Tuning" },
                                            { k: "Tab",   d: "Switch Player" },
                                            { k: "O",     d: "Focus / Open Player" }
                                        ]

                                        delegate: RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 10
                                            Text {
                                                Layout.preferredWidth: 54
                                                text: modelData.k
                                                color: studioWin.vizPrimary
                                                font.family: ms.monoFont
                                                font.pixelSize: 10
                                                font.bold: true
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.d
                                                color: ms.textSub
                                                font.family: ms.uiFont
                                                font.pixelSize: 12
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Single crisp outer hairline border
                        Rectangle {
                            anchors.fill: parent
                            radius: ms.cardRadius
                            color: "transparent"
                            border.width: 1
                            border.color: ms.borderColor
                            z: 30
                        }
                    }
                }
            }
        }
    }
}
