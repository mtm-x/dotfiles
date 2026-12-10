import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

Item {
    id: mp

    property string themeId: "sumi-ink"
    property color accentColor: "#dc2626"
    property color accentAlt: "#991b1b"
    property color accentAura: "#38dc2626"
    property color fgOnAccent: "#ffffff"
    property color bgColor: "#E80A0A0D"
    property color borderColor: "#1FFFFFFF"
    property int panelRadius: 12

    signal toggleMusic()

    property bool mounted: false
    property bool closing: false
    property bool barHovered: false
    property bool popupHovered: false
    property bool seeking: false
    property bool volDragging: false

    property var targetScreen: null
    property int anchorX: 960
    property int barBottomY: 44
    property int playerIndex: 0
    property var lengthCache: ({})
    property int lengthCacheRev: 0

    readonly property int cardWidth: 386
    readonly property int bridgeHeight: 12
    readonly property int padX: 10
    readonly property bool isSumi: themeId === "sumi-ink"
    readonly property int cardRadius: isSumi ? 4 : Math.min(panelRadius + 4, 18)
    readonly property int playRadius: isSumi ? 3 : 17

    readonly property color surfaceBase: {
        if (themeId === "sumi-ink") return "#F408080B";
        if (themeId === "kintsugi") return "#F40B0B10";
        if (themeId === "nordic") return "#F40E131B";
        if (themeId === "matcha") return "#F4101612";
        if (themeId === "terracotta") return "#F4140F0C";
        if (themeId === "yozakura") return "#F40E0A10";
        return "#F40A0A0E";
    }

    readonly property color surfaceScrim: {
        if (themeId === "sumi-ink") return "#B808080B";
        if (themeId === "kintsugi") return "#B80B0B10";
        if (themeId === "nordic") return "#B80E131B";
        if (themeId === "matcha") return "#B8101612";
        if (themeId === "terracotta") return "#B8140F0C";
        if (themeId === "yozakura") return "#B80E0A10";
        return "#B80A0A0E";
    }

    readonly property color surfaceSolid: {
        if (themeId === "sumi-ink") return "#FF08080B";
        if (themeId === "kintsugi") return "#FF0B0B10";
        if (themeId === "nordic") return "#FF0E131B";
        if (themeId === "matcha") return "#FF101612";
        if (themeId === "terracotta") return "#FF140F0C";
        if (themeId === "yozakura") return "#FF0E0A10";
        return "#FF0A0A0E";
    }

    readonly property color surfaceFadeZero: {
        if (themeId === "sumi-ink") return "#0008080B";
        if (themeId === "kintsugi") return "#000B0B10";
        if (themeId === "nordic") return "#000E131B";
        if (themeId === "matcha") return "#00101612";
        if (themeId === "terracotta") return "#00140F0C";
        if (themeId === "yozakura") return "#000E0A10";
        return "#000A0A0E";
    }

    readonly property color btnHoverBg: {
        if (themeId === "sumi-ink") return "#24DC2626";
        if (themeId === "kintsugi") return "#249A8EC2";
        if (themeId === "nordic") return "#247AA2C4";
        if (themeId === "matcha") return "#248FB596";
        if (themeId === "terracotta") return "#26D97757";
        if (themeId === "yozakura") return "#26DFA3B7";
        return "#1FFFFFFF";
    }

    readonly property color textPrimary: {
        if (themeId === "kintsugi") return "#f0eef7";
        if (themeId === "nordic") return "#ebf1f8";
        if (themeId === "matcha") return "#ece8da";
        if (themeId === "terracotta") return "#f6eee5";
        if (themeId === "yozakura") return "#f8f1f5";
        return "#f6f3ec";
    }

    readonly property color textSub: {
        if (themeId === "kintsugi") return "#c7c3d4";
        if (themeId === "nordic") return "#bfcde0";
        if (themeId === "matcha") return "#c8d1c7";
        if (themeId === "terracotta") return "#d6c5b6";
        if (themeId === "yozakura") return "#d4c3ce";
        return "#ccc8c0";
    }

    readonly property color textMuted: {
        if (themeId === "kintsugi") return "#8a8599";
        if (themeId === "nordic") return "#8295ab";
        if (themeId === "matcha") return "#8a9689";
        if (themeId === "terracotta") return "#a3907f";
        if (themeId === "yozakura") return "#9d8795";
        return "#858079";
    }

    // Musical silhouette for the 28-bar interactive waveform scrubber
    readonly property var waveProfile: [
        0.34, 0.56, 0.42, 0.78, 0.92, 0.64, 0.48, 0.84, 0.98, 0.70,
        0.52, 0.88, 0.76, 0.45, 0.66, 0.94, 0.82, 0.58, 0.74, 0.96,
        0.62, 0.44, 0.86, 0.72, 0.50, 0.68, 0.46, 0.36
    ]

    // Ambient waveform bars for browser/stream players that don't expose track length
    readonly property var ambientWave: [
        0.24, 0.40, 0.62, 0.48, 0.82, 0.58, 0.94, 0.72, 0.50, 0.88,
        0.98, 0.68, 0.46, 0.84, 0.76, 0.54, 0.90, 0.64, 0.44, 0.70,
        0.52, 0.36, 0.46, 0.28
    ]

    readonly property var validPlayers: {
        var list = Mpris.players ? Mpris.players.values : [];
        var res = [];
        for (var i = 0; i < list.length; i++) {
            var p = list[i];
            if (p && (p.trackTitle || "") !== "")
                res.push(p);
        }
        return res;
    }

    readonly property var activePlayer: {
        var list = mp.validPlayers;
        if (list.length === 0) return null;
        if (mp.playerIndex >= 0 && mp.playerIndex < list.length)
            return list[mp.playerIndex];
        for (var i = 0; i < list.length; i++) {
            if (list[i].isPlaying) return list[i];
        }
        return list[0];
    }

    readonly property int clampedLeft: {
        var sw = (mp.targetScreen && mp.targetScreen.width > 0) ? mp.targetScreen.width : 1920;
        var totalW = mp.cardWidth + mp.padX * 2;
        var desired = mp.anchorX - Math.round(totalW / 2);
        return Math.max(4, Math.min(sw - totalW - 4, desired));
    }

    function selectDefaultPlayer() {
        var list = mp.validPlayers;
        for (var i = 0; i < list.length; i++) {
            if (list[i].isPlaying) {
                mp.playerIndex = i;
                return;
            }
        }
        mp.playerIndex = 0;
    }

    function enterBar(scr, ax, bottomY) {
        if (mp.validPlayers.length === 0) return;
        mp.barHovered = true;
        if (scr) mp.targetScreen = scr;
        if (ax > 0) mp.anchorX = ax;
        if (bottomY > 0) mp.barBottomY = bottomY;
        closeTimer.stop();
        unloadTimer.stop();

        if (mp.mounted) {
            mp.closing = false;
            return;
        }
        mp.selectDefaultPlayer();
        openTimer.restart();
    }

    function leaveBar() {
        mp.barHovered = false;
        openTimer.stop();
        if (mp.mounted && !mp.popupHovered && !mp.seeking && !mp.volDragging)
            closeTimer.restart();
    }

    function closeNow() {
        openTimer.stop();
        closeTimer.stop();
        mp.barHovered = false;
        mp.popupHovered = false;
        mp.seeking = false;
        mp.volDragging = false;
        if (mp.mounted) {
            mp.closing = true;
            unloadTimer.restart();
        }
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
        mp.closeNow();
        if (p && p.canRaise) {
            p.raise();
        } else {
            mp.toggleMusic();
        }
    }

    function trackCacheKey(p) {
        if (!p) return "";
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
            if (!isNaN(us) && us >= 1000000)
                return us / 1000000.0;
        }
        return 0;
    }

    function rememberLength(p) {
        var key = mp.trackCacheKey(p);
        if (key === "") return;
        var len = mp.rawPlayerLength(p);
        if (len > 0 && mp.lengthCache[key] !== len) {
            var next = Object.assign({}, mp.lengthCache);
            var keys = Object.keys(next);
            if (keys.length > 24)
                delete next[keys[0]];
            next[key] = len;
            mp.lengthCache = next;
            mp.lengthCacheRev++;
        }
    }

    onThemeIdChanged: closeNow()

    onActivePlayerChanged: rememberLength(activePlayer)

    Connections {
        target: mp.activePlayer
        function onLengthChanged() { mp.rememberLength(mp.activePlayer); }
        function onLengthSupportedChanged() { mp.rememberLength(mp.activePlayer); }
        function onMetadataChanged() { mp.rememberLength(mp.activePlayer); }
        function onTrackTitleChanged() { mp.rememberLength(mp.activePlayer); }
        function onTrackChanged() { mp.rememberLength(mp.activePlayer); }
    }

    onValidPlayersChanged: {
        if (mp.validPlayers.length === 0 && mp.mounted) {
            mp.closeNow();
        } else if (mp.playerIndex >= mp.validPlayers.length) {
            mp.selectDefaultPlayer();
        }
    }

    Timer {
        id: openTimer
        interval: 80
        repeat: false
        onTriggered: {
            if (mp.barHovered && mp.validPlayers.length > 0) {
                mp.closing = false;
                mp.mounted = true;
            }
        }
    }

    Timer {
        id: closeTimer
        interval: 240
        repeat: false
        onTriggered: {
            if (!mp.barHovered && !mp.popupHovered && !mp.seeking && !mp.volDragging) {
                mp.closing = true;
                unloadTimer.restart();
            }
        }
    }

    Timer {
        id: unloadTimer
        interval: 185
        repeat: false
        onTriggered: {
            if (mp.closing) {
                mp.mounted = false;
                mp.closing = false;
            }
        }
    }

    // Zero RAM & zero timers when unhovered
    LazyLoader {
        active: mp.mounted

        PanelWindow {
            id: popWin
            screen: mp.targetScreen

            WlrLayershell.namespace: "quickshell-media"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            anchors {
                top: true
                left: true
            }
            margins {
                top: mp.barBottomY
                left: mp.clampedLeft
            }

            readonly property int deckHeight: Math.max(popWin.hasVolume ? 168 : 150, Math.ceil(rightCol.implicitHeight) + 26)

            implicitWidth: mp.cardWidth + mp.padX * 2
            implicitHeight: mp.bridgeHeight + deckHeight + 16

            readonly property var pl: mp.activePlayer
            readonly property bool playing: pl !== null && pl.isPlaying
            readonly property real effectiveLength: {
                var _rev = mp.lengthCacheRev;
                if (!pl) return 0;
                if (pl.lengthSupported && !isNaN(pl.length) && pl.length > 0)
                    return pl.length;
                if (pl.metadata && pl.metadata["mpris:length"] !== undefined) {
                    var us = Number(pl.metadata["mpris:length"]);
                    if (!isNaN(us) && us >= 1000000)
                        return us / 1000000.0;
                }
                var key = mp.trackCacheKey(pl);
                return (key !== "" && mp.lengthCache[key] > 0) ? mp.lengthCache[key] : 0;
            }
            readonly property bool hasLength: effectiveLength > 0
            readonly property bool canRelativeSeek: pl !== null && pl.canSeek
            readonly property bool canSeek: hasLength && canRelativeSeek
            readonly property bool hasVolume: pl !== null && pl.volumeSupported
            readonly property string trackKey: pl ? ((pl.trackTitle || "") + "|" + (pl.trackArtist || "")) : ""
            readonly property real safeVol: (pl && hasVolume && !isNaN(pl.volume)) ? Math.max(0, Math.min(1, pl.volume)) : 1.0
            readonly property string subtitleText: {
                if (!pl) return "";
                var a = pl.trackArtist || "";
                var alb = pl.trackAlbum || "";
                if (a !== "" && alb !== "" && alb !== pl.trackTitle)
                    return a + "  ·  " + alb;
                return a !== "" ? a : alb;
            }
            readonly property string cleanSource: {
                if (!pl) return "MEDIA";
                var id = (pl.identity || "").trim();
                if (id === "") return "MEDIA";
                return id.toUpperCase();
            }

            property real livePos: (pl && pl.positionSupported) ? Math.max(0, pl.position) : 0
            property real dragFrac: 0
            property real hoverSeekFrac: 0
            property real savedVol: 0.7
            property string statusFlash: ""
            property real wavePhase: 0

            function syncPos(resetIfUnsupported) {
                if (mp.seeking) return;
                if (popWin.pl && popWin.pl.positionSupported) {
                    var p = popWin.pl.position;
                    popWin.livePos = (isNaN(p) || p < 0) ? 0 : p;
                } else if (resetIfUnsupported || !popWin.pl) {
                    popWin.livePos = 0;
                }
            }

            function flashStatus(msg) {
                popWin.statusFlash = msg;
                flashTimer.restart();
            }

            onPlChanged: {
                mp.rememberLength(pl);
                syncPos(true);
            }
            onTrackKeyChanged: {
                mp.rememberLength(pl);
                syncPos(true);
                if (cardShell.entered)
                    trackSwapAnim.restart();
            }
            Component.onCompleted: {
                mp.rememberLength(pl);
                syncPos(true);
            }

            Connections {
                target: popWin.pl
                function onPositionChanged() { popWin.syncPos(false); }
                function onTrackChanged() {
                    mp.rememberLength(popWin.pl);
                    popWin.syncPos(true);
                }
            }

            Timer {
                interval: 450
                running: mp.mounted && !mp.closing && popWin.playing && popWin.hasLength
                repeat: true
                onTriggered: {
                    if (popWin.pl && popWin.pl.positionSupported) {
                        popWin.syncPos(false);
                    } else if (!mp.seeking) {
                        popWin.livePos = Math.min(popWin.effectiveLength, popWin.livePos + 0.45);
                    }
                }
            }

            // Gentle ambient wave tick ONLY when playing a stream without length while popup is visible
            Timer {
                interval: 120
                running: mp.mounted && !mp.closing && popWin.playing && !popWin.hasLength
                repeat: true
                onTriggered: popWin.wavePhase = (popWin.wavePhase + 0.42) % 62.83
            }

            Timer {
                id: flashTimer
                interval: 950
                repeat: false
                onTriggered: popWin.statusFlash = ""
            }

            Item {
                id: winBody
                anchors.fill: parent

                HoverHandler {
                    onHoveredChanged: {
                        mp.popupHovered = hovered;
                        if (hovered) {
                            closeTimer.stop();
                            unloadTimer.stop();
                            mp.closing = false;
                        } else if (!mp.barHovered && !mp.seeking && !mp.volDragging) {
                            closeTimer.restart();
                        }
                    }
                }

                WheelHandler {
                    target: null
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: function(ev) {
                        var p = popWin.pl;
                        if (!p) return;
                        var up = ev.angleDelta.y > 0;
                        if (p.volumeSupported) {
                            var nextVol = Math.max(0, Math.min(1, popWin.safeVol + (up ? 0.05 : -0.05)));
                            p.volume = nextVol;
                            popWin.flashStatus("VOL " + Math.round(nextVol * 100) + "%");
                        } else if (popWin.canRelativeSeek) {
                            var delta = up ? 5 : -5;
                            p.seek(delta);
                            if (p.positionSupported)
                                popWin.syncPos(false);
                            else if (popWin.hasLength)
                                popWin.livePos = Math.max(0, Math.min(popWin.effectiveLength, popWin.livePos + delta));
                            popWin.flashStatus(up ? "+5S" : "-5S");
                        }
                    }
                }

                // Springy dropdown shell
                Item {
                    id: cardShell
                    x: mp.padX
                    y: mp.closing ? (mp.bridgeHeight - 12) : (entered ? mp.bridgeHeight : (mp.bridgeHeight - 18))
                    width: mp.cardWidth
                    height: popWin.deckHeight

                    property bool entered: false
                    opacity: mp.closing ? 0 : (entered ? 1 : 0)
                    scale: mp.closing ? 0.96 : (entered ? 1.0 : 0.94)
                    transformOrigin: Item.Top

                    Component.onCompleted: entered = true

                    Behavior on opacity {
                        NumberAnimation {
                            duration: mp.closing ? 145 : 185
                            easing.type: mp.closing ? Easing.InCubic : Easing.OutCubic
                        }
                    }
                    Behavior on y {
                        NumberAnimation {
                            duration: mp.closing ? 165 : 280
                            easing.type: mp.closing ? Easing.InCubic : Easing.OutExpo
                        }
                    }
                    Behavior on scale {
                        NumberAnimation {
                            duration: mp.closing ? 165 : 280
                            easing.type: mp.closing ? Easing.InCubic : Easing.OutExpo
                        }
                    }
                    Behavior on height {
                        NumberAnimation { duration: 220; easing.type: Easing.OutExpo }
                    }

                    ClippingRectangle {
                        id: cardClip
                        anchors.fill: parent
                        radius: mp.cardRadius
                        color: mp.surfaceBase

                        // Ambient blurred art wash across right deck (when cover art exists)
                        Image {
                            id: ambientSource
                            anchors.fill: parent
                            source: (popWin.pl && popWin.pl.trackArtUrl) ? popWin.pl.trackArtUrl : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            sourceSize: Qt.size(128, 128)
                            visible: false
                            layer.enabled: status === Image.Ready
                        }

                        MultiEffect {
                            anchors.fill: parent
                            source: ambientSource
                            visible: ambientSource.status === Image.Ready
                            opacity: popWin.playing ? 0.78 : 0.48
                            blurEnabled: true
                            blur: 0.85
                            blurMax: 44
                            saturation: 0.48
                            brightness: -0.10
                            autoPaddingEnabled: false
                            Behavior on opacity { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            color: ambientSource.status === Image.Ready ? mp.surfaceScrim : mp.surfaceBase
                        }

                        // ── LEFT UNOBSTRUCTED VISUAL STAGE (142px wide) ──
                        Item {
                            id: leftStage
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: 142
                            clip: true

                            // MODE A: Full-bleed crisp cover art
                            Image {
                                id: heroArt
                                anchors.fill: parent
                                source: (popWin.pl && popWin.pl.trackArtUrl) ? popWin.pl.trackArtUrl : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: false
                                sourceSize: Qt.size(300, 340)
                                mipmap: true
                                scale: artMa.containsMouse ? 1.07 : (popWin.playing ? 1.03 : 1.0)
                                opacity: status === Image.Ready ? 1.0 : 0.0
                                Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutExpo } }
                                Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                            }

                            // MODE B: Precision Spinning Vinyl + Pivoting Tonearm (clean, unobstructed)
                            Item {
                                id: vinylStage
                                anchors.fill: parent
                                visible: heroArt.status !== Image.Ready

                                // Soft ambient glow behind platter
                                Rectangle {
                                    anchors.centerIn: disc
                                    width: 118
                                    height: 118
                                    radius: 59
                                    color: mp.accentColor
                                    opacity: popWin.playing ? 0.14 : 0.04
                                    scale: popWin.playing ? 1.04 : 0.92
                                    Behavior on opacity { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
                                    Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.OutExpo } }
                                }

                                Rectangle {
                                    id: disc
                                    width: 108
                                    height: 108
                                    radius: 54
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: 15
                                    color: "#0b0b0f"
                                    border.width: 1
                                    border.color: "#22FFFFFF"
                                    scale: popWin.playing ? 1.0 : 0.95
                                    Behavior on scale { NumberAnimation { duration: 340; easing.type: Easing.OutExpo } }

                                    RotationAnimation on rotation {
                                        from: 0
                                        to: 360
                                        duration: 9500
                                        loops: Animation.Infinite
                                        running: mp.mounted && !mp.closing && heroArt.status !== Image.Ready
                                        paused: !popWin.playing
                                    }

                                    // Brushed diagonal light sheen
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 54
                                        gradient: Gradient {
                                            GradientStop { position: 0.0; color: "#16FFFFFF" }
                                            GradientStop { position: 0.44; color: "transparent" }
                                            GradientStop { position: 0.56; color: "#12FFFFFF" }
                                            GradientStop { position: 1.0; color: "transparent" }
                                        }
                                    }

                                    // Concentric grooves
                                    Repeater {
                                        model: [92, 76, 60, 44]
                                        delegate: Rectangle {
                                            anchors.centerIn: parent
                                            width: modelData
                                            height: modelData
                                            radius: modelData / 2
                                            color: "transparent"
                                            border.width: 1
                                            border.color: index % 2 === 0 ? "#16FFFFFF" : "#0CFFFFFF"
                                        }
                                    }

                                    // Center label + spindle
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 30
                                        height: 30
                                        radius: 15
                                        color: mp.accentColor
                                        border.width: 2
                                        border.color: "#44000000"

                                        Rectangle {
                                            width: 4
                                            height: 2
                                            radius: 1
                                            anchors.top: parent.top
                                            anchors.topMargin: 4
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            color: mp.fgOnAccent
                                            opacity: 0.7
                                        }

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 6
                                            height: 6
                                            radius: 3
                                            color: "#09090d"
                                        }
                                    }
                                }

                                // Pivoting Tonearm
                                Item {
                                    width: 14
                                    height: 14
                                    x: 117
                                    y: Math.max(14, Math.round((parent.height - 108) / 2) - 4)
                                    rotation: popWin.playing ? 23 : 3
                                    transformOrigin: Item.Center
                                    Behavior on rotation {
                                        NumberAnimation { duration: 480; easing.type: Easing.OutExpo }
                                    }

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 12
                                        height: 12
                                        radius: 6
                                        color: "#1b1b22"
                                        border.width: 1
                                        border.color: "#38FFFFFF"

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 4
                                            height: 4
                                            radius: 2
                                            color: mp.textMuted
                                        }
                                    }

                                    Rectangle {
                                        x: 6
                                        y: 7
                                        width: 2
                                        height: 54
                                        radius: 1
                                        color: "#99FFFFFF"
                                    }

                                    Rectangle {
                                        x: 3
                                        y: 57
                                        width: 7
                                        height: 11
                                        radius: 2
                                        rotation: 12
                                        color: popWin.playing ? mp.accentColor : mp.textMuted
                                        Behavior on color { ColorAnimation { duration: 240 } }
                                    }
                                }
                            }

                            // Smooth right-edge vignette dissolve (only over album art)
                            Rectangle {
                                visible: heroArt.status === Image.Ready
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: 48
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: mp.surfaceFadeZero }
                                    GradientStop { position: 1.0; color: mp.surfaceScrim }
                                }
                            }

                            // Subtle vertical hairline separator in vinyl mode
                            Rectangle {
                                visible: heroArt.status !== Image.Ready
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.topMargin: 16
                                anchors.bottomMargin: 16
                                width: 1
                                color: "#12FFFFFF"
                            }

                            // Hover launch overlay
                            Rectangle {
                                anchors.fill: parent
                                color: artMa.containsMouse ? "#42000000" : "transparent"
                                Behavior on color { ColorAnimation { duration: 150 } }

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 34
                                    height: 34
                                    radius: 17
                                    color: "#CC09090D"
                                    border.width: 1
                                    border.color: "#38FFFFFF"
                                    opacity: artMa.containsMouse ? 1.0 : 0.0
                                    scale: artMa.containsMouse ? 1.0 : 0.72
                                    Behavior on opacity { NumberAnimation { duration: 140 } }
                                    Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutBack } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰏌"
                                        color: mp.textPrimary
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 15
                                    }
                                }
                            }

                            MouseArea {
                                id: artMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mp.openPlayerApp(popWin.pl)
                            }
                        }

                        // ── RIGHT EDITORIAL CONTROL STAGE ──
                        ColumnLayout {
                            id: rightCol
                            anchors.left: leftStage.right
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 14
                            anchors.rightMargin: 16
                            anchors.topMargin: 13
                            anchors.bottomMargin: 12
                            spacing: 6

                            property real slideX: cardShell.entered ? 0 : 12
                            transform: Translate { x: rightCol.slideX }
                            Behavior on slideX {
                                NumberAnimation { duration: 300; easing.type: Easing.OutExpo }
                            }

                            SequentialAnimation {
                                id: trackSwapAnim
                                ParallelAnimation {
                                    NumberAnimation { target: metaBlock; property: "opacity"; to: 0.25; duration: 75; easing.type: Easing.InQuad }
                                    NumberAnimation { target: metaShift; property: "x"; to: 10; duration: 75; easing.type: Easing.InQuad }
                                }
                                ParallelAnimation {
                                    NumberAnimation { target: metaBlock; property: "opacity"; to: 1.0; duration: 220; easing.type: Easing.OutCubic }
                                    NumberAnimation { target: metaShift; property: "x"; to: 0; duration: 240; easing.type: Easing.OutExpo }
                                }
                            }

                            // Top micro-header: 3-bar live EQ + single player source label + multi-player switcher
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 7

                                // Minimal 3-bar live equalizer
                                Row {
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 1.5
                                    height: 9

                                    Repeater {
                                        model: [
                                            { lo: 2, hi: 8, up: 250, dn: 330, wait: 0 },
                                            { lo: 3, hi: 9, up: 200, dn: 280, wait: 80 },
                                            { lo: 2, hi: 7, up: 290, dn: 230, wait: 150 }
                                        ]

                                        delegate: Item {
                                            width: 2
                                            height: 9
                                            Rectangle {
                                                id: eqB
                                                anchors.bottom: parent.bottom
                                                width: 2
                                                height: 2
                                                radius: 1
                                                color: popWin.playing ? mp.accentColor : mp.textMuted
                                                property bool live: mp.mounted && !mp.closing && popWin.playing
                                                onLiveChanged: {
                                                    if (!live) { eqSeq.stop(); height = 2; }
                                                    else eqSeq.restart();
                                                }
                                                Component.onCompleted: { if (live) eqSeq.restart(); }
                                                SequentialAnimation {
                                                    id: eqSeq
                                                    loops: Animation.Infinite
                                                    PauseAnimation { duration: modelData.wait }
                                                    NumberAnimation { target: eqB; property: "height"; to: modelData.hi; duration: modelData.up; easing.type: Easing.InOutSine }
                                                    NumberAnimation { target: eqB; property: "height"; to: modelData.lo; duration: modelData.dn; easing.type: Easing.InOutSine }
                                                }
                                            }
                                        }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: popWin.statusFlash !== ""
                                        ? popWin.statusFlash
                                        : popWin.cleanSource
                                    color: popWin.statusFlash !== "" ? mp.accentColor : mp.textMuted
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 9
                                    font.bold: true
                                    font.letterSpacing: 1.0
                                    elide: Text.ElideRight
                                }

                                Row {
                                    visible: mp.validPlayers.length > 1
                                    spacing: 4

                                    Text {
                                        text: "‹"
                                        color: pPrevMa.containsMouse ? mp.accentColor : mp.textMuted
                                        font.family: "Inter"
                                        font.pixelSize: 13
                                        font.bold: true
                                        MouseArea {
                                            id: pPrevMa
                                            anchors.fill: parent
                                            anchors.margins: -4
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                var n = mp.validPlayers.length;
                                                if (n > 1) mp.playerIndex = (mp.playerIndex - 1 + n) % n;
                                            }
                                        }
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: (mp.playerIndex + 1) + "/" + mp.validPlayers.length
                                        color: mp.textMuted
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 9
                                    }

                                    Text {
                                        text: "›"
                                        color: pNextMa.containsMouse ? mp.accentColor : mp.textMuted
                                        font.family: "Inter"
                                        font.pixelSize: 13
                                        font.bold: true
                                        MouseArea {
                                            id: pNextMa
                                            anchors.fill: parent
                                            anchors.margins: -4
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                var n = mp.validPlayers.length;
                                                if (n > 1) mp.playerIndex = (mp.playerIndex + 1) % n;
                                            }
                                        }
                                    }
                                }
                            }

                            // Track Title (clean elide/2-line wrap — never chops a letter in half!) + Artist
                            ColumnLayout {
                                id: metaBlock
                                Layout.fillWidth: true
                                spacing: 2
                                transform: Translate { id: metaShift; x: 0 }

                                Text {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: popWin.pl ? (popWin.pl.trackTitle || "") : ""
                                    color: titleMa.containsMouse ? mp.accentColor : mp.textPrimary
                                    font.family: "Inter"
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    wrapMode: popWin.subtitleText === "" ? Text.Wrap : Text.NoWrap
                                    maximumLineCount: popWin.subtitleText === "" ? 2 : 1
                                    elide: Text.ElideRight
                                    lineHeight: 1.12
                                    Behavior on color { ColorAnimation { duration: 130 } }

                                    MouseArea {
                                        id: titleMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mp.openPlayerApp(popWin.pl)
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    visible: popWin.subtitleText !== ""
                                    text: popWin.subtitleText
                                    color: mp.textMuted
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }

                            Item {
                                Layout.fillHeight: true
                                Layout.minimumHeight: 2
                            }

                            // ── WAVEFORM SLOT: Interactive 28-bar Scrubber (when length known) OR Live 24-bar Ambient Wave (browser/stream) ──
                            ColumnLayout {
                                visible: popWin.hasLength
                                Layout.fillWidth: true
                                spacing: 3
                                z: 5

                                Item {
                                    id: waveWrap
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 20

                                    readonly property real frac: {
                                        if (!popWin.hasLength) return 0;
                                        if (mp.seeking) return popWin.dragFrac;
                                        return Math.max(0, Math.min(1, popWin.livePos / popWin.effectiveLength));
                                    }

                                    Rectangle {
                                        id: seekTip
                                        readonly property bool active: popWin.canSeek && (seekMa.containsMouse || mp.seeking)
                                        readonly property real tipFrac: mp.seeking ? popWin.dragFrac : popWin.hoverSeekFrac
                                        visible: opacity > 0.01
                                        opacity: active ? 1.0 : 0.0
                                        y: active ? -20 : -14
                                        x: Math.max(0, Math.min(parent.width - width, parent.width * tipFrac - width / 2))
                                        width: tipTxt.implicitWidth + 10
                                        height: 17
                                        radius: mp.isSumi ? 2 : 6
                                        color: mp.surfaceSolid
                                        border.width: 1
                                        border.color: mp.borderColor
                                        z: 10

                                        Behavior on opacity { NumberAnimation { duration: 110 } }
                                        Behavior on y { NumberAnimation { duration: 150; easing.type: Easing.OutExpo } }

                                        Text {
                                            id: tipTxt
                                            anchors.centerIn: parent
                                            text: popWin.hasLength ? mp.formatDuration(seekTip.tipFrac * popWin.effectiveLength) : "0:00"
                                            color: mp.textPrimary
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 9
                                            font.bold: true
                                        }
                                    }

                                    Row {
                                        anchors.fill: parent
                                        spacing: 3

                                        Repeater {
                                            model: mp.waveProfile.length

                                            delegate: Item {
                                                readonly property int totalBars: mp.waveProfile.length
                                                readonly property real barPos: (index + 0.5) / totalBars
                                                readonly property bool played: barPos <= waveWrap.frac
                                                readonly property bool isHead: Math.abs(barPos - waveWrap.frac) < (0.85 / totalBars)
                                                readonly property bool inPreview: seekMa.containsMouse && !mp.seeking && barPos <= popWin.hoverSeekFrac && !played
                                                readonly property real hoverDist: seekMa.containsMouse ? Math.abs(barPos - popWin.hoverSeekFrac) : 1.0
                                                readonly property real boost: (seekMa.containsMouse && hoverDist < 0.14) ? (1.0 + (0.14 - hoverDist) * 2.2) : 1.0

                                                width: Math.max(2, (waveWrap.width - (totalBars - 1) * 3) / totalBars)
                                                height: waveWrap.height

                                                Rectangle {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width
                                                    height: Math.min(waveWrap.height, Math.max(3, Math.round(mp.waveProfile[index] * (parent.isHead ? 18 : 15) * parent.boost)))
                                                    radius: Math.min(2, width / 2)
                                                    color: parent.isHead
                                                        ? mp.textPrimary
                                                        : (parent.played ? mp.accentColor : (parent.inPreview ? mp.accentAlt : "#26FFFFFF"))
                                                    opacity: parent.isHead ? 1.0 : (parent.played ? 0.92 : (parent.inPreview ? 0.55 : 0.72))

                                                    Behavior on height { NumberAnimation { duration: 130; easing.type: Easing.OutExpo } }
                                                    Behavior on color { ColorAnimation { duration: 110 } }
                                                }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: seekMa
                                        anchors.fill: parent
                                        enabled: popWin.canSeek
                                        hoverEnabled: true
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                                        function calcFrac(mx) {
                                            return Math.max(0, Math.min(1, mx / Math.max(1, width)));
                                        }
                                        onPressed: function(ev) { mp.seeking = true; popWin.dragFrac = calcFrac(ev.x); }
                                        onPositionChanged: function(ev) {
                                            var f = calcFrac(ev.x);
                                            popWin.hoverSeekFrac = f;
                                            if (pressed) popWin.dragFrac = f;
                                        }
                                        onReleased: function(ev) {
                                            popWin.dragFrac = calcFrac(ev.x);
                                            if (popWin.pl && popWin.hasLength) {
                                                var target = popWin.dragFrac * popWin.effectiveLength;
                                                if (popWin.pl.positionSupported && popWin.pl.lengthSupported && popWin.pl.length > 0) {
                                                    popWin.pl.position = target;
                                                } else if (popWin.pl.canSeek) {
                                                    popWin.pl.seek(target - popWin.livePos);
                                                }
                                                popWin.livePos = target;
                                            }
                                            mp.seeking = false;
                                            if (!mp.barHovered && !mp.popupHovered && !mp.volDragging)
                                                closeTimer.restart();
                                        }
                                        onCanceled: mp.seeking = false
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true

                                    Text {
                                        text: mp.formatDuration(mp.seeking && popWin.hasLength ? (popWin.dragFrac * popWin.effectiveLength) : popWin.livePos)
                                        color: mp.seeking ? mp.accentColor : mp.textMuted
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 9
                                    }

                                    Item { Layout.fillWidth: true }

                                    Text {
                                        text: popWin.hasLength ? mp.formatDuration(popWin.effectiveLength) : "0:00"
                                        color: mp.textMuted
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 9
                                    }
                                }
                            }

                            // Live breathing 24-bar ambient waveform for browser/stream players (eliminates empty middle gap)
                            Item {
                                id: ambientWaveWrap
                                visible: !popWin.hasLength
                                Layout.fillWidth: true
                                Layout.preferredHeight: 18

                                Row {
                                    anchors.fill: parent
                                    spacing: 4

                                    Repeater {
                                        model: mp.ambientWave.length

                                        delegate: Item {
                                            readonly property int n: mp.ambientWave.length
                                            readonly property real baseAmp: mp.ambientWave[index]
                                            readonly property real mod: popWin.playing
                                                ? (0.45 + 0.55 * Math.abs(Math.sin(popWin.wavePhase + index * 0.55)))
                                                : 0.14

                                            width: Math.max(2, (ambientWaveWrap.width - (n - 1) * 4) / n)
                                            height: ambientWaveWrap.height

                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width
                                                height: Math.max(2.5, Math.round(parent.baseAmp * 16 * parent.mod))
                                                radius: width / 2
                                                color: popWin.playing ? mp.accentColor : "#2AFFFFFF"
                                                opacity: popWin.playing ? (0.35 + 0.55 * parent.mod) : 0.45

                                                Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.InOutSine } }
                                                Behavior on opacity { NumberAnimation { duration: 180 } }
                                            }
                                        }
                                    }
                                }
                            }

                            // ── BALANCED TRANSPORT ROW ──
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                // Left Utility: Shuffle or -10s
                                Rectangle {
                                    id: leftUtilBtn
                                    readonly property bool useShuffle: popWin.pl !== null && popWin.pl.shuffleSupported
                                    readonly property bool useSeek: !useShuffle && popWin.canRelativeSeek
                                    readonly property bool active: useShuffle && popWin.pl.shuffle
                                    visible: useShuffle || useSeek
                                    Layout.preferredWidth: 30
                                    Layout.preferredHeight: 30
                                    radius: mp.isSumi ? 2 : 9
                                    color: leftUtilMa.containsMouse ? mp.btnHoverBg : "transparent"
                                    scale: leftUtilMa.pressed ? 0.88 : 1.0
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                                    Text {
                                        anchors.centerIn: parent
                                        anchors.verticalCenterOffset: leftUtilBtn.active ? -2 : 0
                                        text: leftUtilBtn.useShuffle ? "󰒟" : "󰒫"
                                        color: leftUtilBtn.active ? mp.accentColor : (leftUtilMa.containsMouse ? mp.textPrimary : mp.textMuted)
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                    }

                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 3
                                        width: leftUtilBtn.active ? 4 : 0
                                        height: 4
                                        radius: 2
                                        color: mp.accentColor
                                        Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutExpo } }
                                    }

                                    MouseArea {
                                        id: leftUtilMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (!popWin.pl) return;
                                            if (leftUtilBtn.useShuffle) {
                                                popWin.pl.shuffle = !popWin.pl.shuffle;
                                                popWin.flashStatus(popWin.pl.shuffle ? "SHUFFLE ON" : "SHUFFLE OFF");
                                            } else if (popWin.canRelativeSeek) {
                                                popWin.pl.seek(-10);
                                                if (popWin.pl.positionSupported)
                                                    popWin.syncPos(false);
                                                else if (popWin.hasLength)
                                                    popWin.livePos = Math.max(0, popWin.livePos - 10);
                                                popWin.flashStatus("-10S");
                                            }
                                        }
                                    }
                                }

                                Item { Layout.fillWidth: true; Layout.minimumWidth: 0 }

                                RowLayout {
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 8

                                    // Previous
                                    Rectangle {
                                        id: prevBtn
                                        readonly property bool canPrev: popWin.pl !== null && popWin.pl.canGoPrevious
                                        Layout.preferredWidth: 36
                                        Layout.preferredHeight: 34
                                        radius: mp.isSumi ? 2 : 11
                                        color: (canPrev && prevMa.containsMouse) ? mp.btnHoverBg : "transparent"
                                        opacity: canPrev ? 1.0 : 0.28
                                        scale: prevMa.pressed ? 0.90 : 1.0
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                                        Text {
                                            anchors.centerIn: parent
                                            anchors.horizontalCenterOffset: prevMa.pressed ? -2 : 0
                                            text: "󰒮"
                                            color: prevMa.containsMouse ? mp.textPrimary : mp.textSub
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 18
                                            Behavior on anchors.horizontalCenterOffset { NumberAnimation { duration: 90 } }
                                        }

                                        MouseArea {
                                            id: prevMa
                                            anchors.fill: parent
                                            enabled: prevBtn.canPrev
                                            hoverEnabled: true
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: if (popWin.pl) popWin.pl.previous()
                                        }
                                    }

                                    // Play / Pause Hero Pill
                                    Item {
                                        Layout.preferredWidth: 48
                                        Layout.preferredHeight: 34

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 48
                                            height: 34
                                            radius: mp.playRadius
                                            color: mp.accentColor
                                            opacity: popWin.playing ? (playMa.containsMouse ? 0.34 : 0.16) : 0.0
                                            scale: popWin.playing ? (playMa.containsMouse ? 1.18 : 1.10) : 0.90
                                            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                                            Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutExpo } }
                                        }

                                        Rectangle {
                                            id: playBtn
                                            readonly property bool canToggle: popWin.pl !== null && (popWin.pl.canTogglePlaying || popWin.pl.canPlay || popWin.pl.canPause)
                                            anchors.fill: parent
                                            radius: mp.playRadius
                                            color: mp.accentColor
                                            opacity: canToggle ? 1.0 : 0.38
                                            scale: playMa.pressed ? 0.90 : (playMa.containsMouse ? 1.05 : 1.0)
                                            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack } }

                                            Text {
                                                anchors.centerIn: parent
                                                anchors.horizontalCenterOffset: popWin.playing ? 0 : 1
                                                text: popWin.playing ? "󰏤" : "󰐊"
                                                color: mp.fgOnAccent
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.pixelSize: 17
                                            }

                                            MouseArea {
                                                id: playMa
                                                anchors.fill: parent
                                                enabled: playBtn.canToggle
                                                hoverEnabled: true
                                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                onClicked: if (popWin.pl) popWin.pl.togglePlaying()
                                            }
                                        }
                                    }

                                    // Next
                                    Rectangle {
                                        id: nextBtn
                                        readonly property bool canNext: popWin.pl !== null && popWin.pl.canGoNext
                                        Layout.preferredWidth: 36
                                        Layout.preferredHeight: 34
                                        radius: mp.isSumi ? 2 : 11
                                        color: (canNext && nextMa.containsMouse) ? mp.btnHoverBg : "transparent"
                                        opacity: canNext ? 1.0 : 0.28
                                        scale: nextMa.pressed ? 0.90 : 1.0
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                                        Text {
                                            anchors.centerIn: parent
                                            anchors.horizontalCenterOffset: nextMa.pressed ? 2 : 0
                                            text: "󰒭"
                                            color: nextMa.containsMouse ? mp.textPrimary : mp.textSub
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 18
                                            Behavior on anchors.horizontalCenterOffset { NumberAnimation { duration: 90 } }
                                        }

                                        MouseArea {
                                            id: nextMa
                                            anchors.fill: parent
                                            enabled: nextBtn.canNext
                                            hoverEnabled: true
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: if (popWin.pl) popWin.pl.next()
                                        }
                                    }
                                }

                                Item { Layout.fillWidth: true; Layout.minimumWidth: 0 }

                                // Right Utility: Loop or +10s
                                Rectangle {
                                    id: rightUtilBtn
                                    readonly property bool useLoop: popWin.pl !== null && popWin.pl.loopSupported
                                    readonly property bool useSeek: !useLoop && popWin.canRelativeSeek
                                    readonly property bool active: useLoop && popWin.pl.loopState !== MprisLoopState.None
                                    visible: useLoop || useSeek
                                    Layout.preferredWidth: 30
                                    Layout.preferredHeight: 30
                                    radius: mp.isSumi ? 2 : 9
                                    color: rightUtilMa.containsMouse ? mp.btnHoverBg : "transparent"
                                    scale: rightUtilMa.pressed ? 0.88 : 1.0
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                                    Text {
                                        anchors.centerIn: parent
                                        anchors.verticalCenterOffset: rightUtilBtn.active ? -2 : 0
                                        text: {
                                            if (!rightUtilBtn.useLoop) return "󰒬";
                                            if (popWin.pl && popWin.pl.loopState === MprisLoopState.Track) return "󰑘";
                                            return "󰑖";
                                        }
                                        color: rightUtilBtn.active ? mp.accentColor : (rightUtilMa.containsMouse ? mp.textPrimary : mp.textMuted)
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                    }

                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 3
                                        width: rightUtilBtn.active ? 4 : 0
                                        height: 4
                                        radius: 2
                                        color: mp.accentColor
                                        Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutExpo } }
                                    }

                                    MouseArea {
                                        id: rightUtilMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (!popWin.pl) return;
                                            if (rightUtilBtn.useLoop) {
                                                mp.cycleLoop(popWin.pl);
                                                var st = popWin.pl.loopState;
                                                popWin.flashStatus(st === MprisLoopState.Track ? "LOOP ONE" : (st === MprisLoopState.Playlist ? "LOOP ALL" : "LOOP OFF"));
                                            } else if (popWin.canRelativeSeek) {
                                                popWin.pl.seek(10);
                                                if (popWin.pl.positionSupported)
                                                    popWin.syncPos(false);
                                                else if (popWin.hasLength)
                                                    popWin.livePos = Math.min(popWin.effectiveLength, popWin.livePos + 10);
                                                popWin.flashStatus("+10S");
                                            }
                                        }
                                    }
                                }
                            }

                            // Clean Slim Volume Rail (only when player exposes MPRIS volume)
                            RowLayout {
                                visible: popWin.hasVolume
                                Layout.fillWidth: true
                                Layout.topMargin: 1
                                spacing: 8

                                Text {
                                    text: popWin.safeVol <= 0.005 ? "󰝟" : (popWin.safeVol < 0.45 ? "󰖀" : "󰕾")
                                    color: volIconMa.containsMouse ? mp.accentColor : mp.textMuted
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12

                                    MouseArea {
                                        id: volIconMa
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (!popWin.pl) return;
                                            if (popWin.safeVol > 0.01) {
                                                popWin.savedVol = popWin.safeVol;
                                                popWin.pl.volume = 0;
                                            } else {
                                                popWin.pl.volume = Math.max(0.25, popWin.savedVol);
                                            }
                                        }
                                    }
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 12

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: (volSliderMa.containsMouse || mp.volDragging) ? 4 : 2.5
                                        radius: height / 2
                                        color: "#22FFFFFF"
                                        Behavior on height { NumberAnimation { duration: 120 } }

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            width: Math.max(0, parent.width * popWin.safeVol)
                                            radius: parent.radius
                                            color: (volSliderMa.containsMouse || mp.volDragging) ? mp.accentColor : mp.textSub
                                            opacity: (volSliderMa.containsMouse || mp.volDragging) ? 1.0 : 0.72
                                        }
                                    }

                                    MouseArea {
                                        id: volSliderMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor

                                        function applyVol(mx) {
                                            if (!popWin.pl) return;
                                            popWin.pl.volume = Math.max(0, Math.min(1, mx / Math.max(1, width)));
                                        }
                                        onPressed: function(ev) { mp.volDragging = true; applyVol(ev.x); }
                                        onPositionChanged: function(ev) { if (pressed) applyVol(ev.x); }
                                        onReleased: {
                                            mp.volDragging = false;
                                            if (!mp.barHovered && !mp.popupHovered && !mp.seeking)
                                                closeTimer.restart();
                                        }
                                        onCanceled: mp.volDragging = false
                                    }
                                }

                                Text {
                                    Layout.minimumWidth: 28
                                    horizontalAlignment: Text.AlignRight
                                    text: Math.round(popWin.safeVol * 100) + "%"
                                    color: mp.textMuted
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 9
                                }
                            }
                        }

                        // Crisp outer rim border
                        Rectangle {
                            anchors.fill: parent
                            radius: mp.cardRadius
                            color: "transparent"
                            border.width: 1
                            border.color: mp.borderColor
                        }
                    }
                }
            }
        }
    }
}
