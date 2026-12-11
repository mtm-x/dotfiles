import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Pipewire
import QtQuick
import QtQuick.Layouts

Item {
    id: ap

    property color accentColor: "#dc2626"
    property color accentAlt: "#991b1b"
    property color accentAura: "#38dc2626"
    property color fgOnAccent: "#ffffff"
    property color panelBg: "#EB09090C"
    property color cardBg: "#FF111116"
    property color cardIdleBg: "#CC0B0B0F"
    property color borderColor: "#1BFFFFFF"
    property int panelRadius: 12
    property int topMargin: 44

    property bool open: false
    property string activeTab: "output" // "output" | "apps" | "input"

    function toggle() {
        ap.open = !ap.open;
    }

    function close() {
        ap.open = false;
    }

    function cleanLabel(node) {
        if (!node) return "No Device";
        var props = node.properties || {};
        var s = node.description || props["node.description"] || node.nickname || props["node.nick"] || node.name || "Audio Device";
        var prefixes = [
            "Radeon High Definition Audio Controller ",
            "Ryzen HD Audio Controller ",
            "Built-in Audio ",
            "HD-Audio Generic "
        ];
        for (var i = 0; i < prefixes.length; i++) {
            if (s.indexOf(prefixes[i]) === 0)
                s = s.slice(prefixes[i].length);
        }
        s = s.replace(/ \(Stereo\)$/, "");
        s = s.replace(/ Output$/, "");
        s = s.replace(/ Analog Stereo$/, "");
        s = s.replace(/ Mono$/, "");
        // Compact noisy HDMI / DisplayPort labels
        var hdmiMatch = s.match(/^HDMI \/ DisplayPort (\d+)(?: Output)?(?:\s*\[(.+)\])?$/);
        if (hdmiMatch) {
            s = "HDMI " + hdmiMatch[1] + (hdmiMatch[2] ? (" · " + hdmiMatch[2]) : "");
        }
        if (s === "Speaker") s = "Laptop Speaker";
        if (s === "Digital Microphone") s = "Digital Mic";
        if (s === "Stereo Microphone") s = "Stereo Mic";
        return s.trim() !== "" ? s.trim() : (node.name || "Audio Device");
    }

    function deviceKind(node) {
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
        var kind = deviceKind(node);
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

    function appTitle(node) {
        if (!node) return "Application";
        var props = node.properties || {};
        return props["application.name"] || node.description || node.nickname || node.name || "Application";
    }

    function appSubtitle(node) {
        if (!node) return "";
        var props = node.properties || {};
        var media = props["media.name"] || "";
        var title = appTitle(node);
        if (media === "" || media === title) return "";
        return media;
    }

    function resolveAppIcon(node) {
        if (!node) return "";
        var props = node.properties || {};
        var candidates = [
            props["application.icon-name"],
            props["application.process.binary"],
            props["application.name"],
            node.name
        ];
        for (var i = 0; i < candidates.length; i++) {
            var c = candidates[i];
            if (!c || c === "") continue;
            var direct = Quickshell.iconPath(c, true);
            if (direct && direct !== "") return direct;
            var entry = DesktopEntries.heuristicLookup(c);
            if (entry && entry.icon) {
                var looked = Quickshell.iconPath(entry.icon, true);
                if (looked && looked !== "") return looked;
            }
        }
        return "";
    }

    function safeVol(node) {
        if (!node || !node.audio) return 0;
        var v = node.audio.volume;
        if (isNaN(v) || v < 0) return 0;
        return Math.min(1.0, v);
    }

    function safePct(node) {
        return Math.round(safeVol(node) * 100);
    }

    function padPct(pct) {
        return pct < 10 ? ("0" + pct) : String(pct);
    }

    function setNodeVol(node, frac) {
        if (!node || !node.audio) return;
        var v = Math.max(0.0, Math.min(1.0, frac));
        if (v > 0 && node.audio.muted)
            node.audio.muted = false;
        node.audio.volume = v;
    }

    function toggleNodeMute(node) {
        if (!node || !node.audio) return;
        node.audio.muted = !node.audio.muted;
    }

    function selectSink(node) {
        if (!node) return;
        Pipewire.preferredDefaultAudioSink = node;
    }

    function selectSource(node) {
        if (!node) return;
        Pipewire.preferredDefaultAudioSource = node;
    }

    function resetSinkAuto() {
        Pipewire.preferredDefaultAudioSink = null;
    }

    function resetSourceAuto() {
        Pipewire.preferredDefaultAudioSource = null;
    }

    // Zero RAM & zero PipeWire tracking when closed
    LazyLoader {
        active: ap.open

        PanelWindow {
            id: audioWin

            property bool _focusReleased: false
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-audio"
            WlrLayershell.keyboardFocus: audioWin._focusReleased ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            Timer {
                interval: 60
                running: true
                onTriggered: audioWin._focusReleased = true
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            readonly property var allNodes: Pipewire.nodes.values

            readonly property var sinks: {
                var list = [];
                for (var i = 0; i < allNodes.length; i++) {
                    var n = allNodes[i];
                    if (!n || !n.audio) continue;
                    if (n.type === PwNodeType.AudioSink)
                        list.push(n);
                }
                var activeId = Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.id : -1;
                function rank(n) {
                    if (n.id === activeId) return 0;
                    var k = ap.deviceKind(n);
                    if (k === "USB" || k === "Bluetooth") return 1;
                    if (k === "Built-in") return 2;
                    if (k === "Display") return 3;
                    return 4;
                }
                list.sort(function(a, b) {
                    var ra = rank(a), rb = rank(b);
                    if (ra !== rb) return ra - rb;
                    return ap.cleanLabel(a).localeCompare(ap.cleanLabel(b));
                });
                return list;
            }

            readonly property var sources: {
                var list = [];
                for (var i = 0; i < allNodes.length; i++) {
                    var n = allNodes[i];
                    if (!n || !n.audio) continue;
                    if (n.type === PwNodeType.AudioSource) {
                        if (n.name && n.name.endsWith(".monitor")) continue;
                        list.push(n);
                    }
                }
                var activeId = Pipewire.defaultAudioSource ? Pipewire.defaultAudioSource.id : -1;
                function rank(n) {
                    if (n.id === activeId) return 0;
                    var k = ap.deviceKind(n);
                    if (k === "USB" || k === "Bluetooth") return 1;
                    if (k === "Built-in") return 2;
                    return 3;
                }
                list.sort(function(a, b) {
                    var ra = rank(a), rb = rank(b);
                    if (ra !== rb) return ra - rb;
                    return ap.cleanLabel(a).localeCompare(ap.cleanLabel(b));
                });
                return list;
            }

            readonly property var appStreams: {
                var list = [];
                for (var i = 0; i < allNodes.length; i++) {
                    var n = allNodes[i];
                    if (!n || !n.audio) continue;
                    if (n.type === PwNodeType.AudioOutStream)
                        list.push(n);
                }
                return list;
            }

            // Metadata/volume/mute only — NEVER creates peak-detect capture streams
            PwObjectTracker {
                objects: {
                    var list = [];
                    if (Pipewire.defaultAudioSink) list.push(Pipewire.defaultAudioSink);
                    if (Pipewire.defaultAudioSource) list.push(Pipewire.defaultAudioSource);
                    for (var i = 0; i < audioWin.sinks.length; i++) list.push(audioWin.sinks[i]);
                    for (var j = 0; j < audioWin.sources.length; j++) list.push(audioWin.sources[j]);
                    for (var k = 0; k < audioWin.appStreams.length; k++) list.push(audioWin.appStreams[k]);
                    return list;
                }
            }

            readonly property var activeSink: Pipewire.defaultAudioSink
            readonly property var activeSource: Pipewire.defaultAudioSource
            readonly property bool sinkMuted: activeSink && activeSink.audio ? activeSink.audio.muted : false
            readonly property bool srcMuted: activeSource && activeSource.audio ? activeSource.audio.muted : false

            Item {
                id: audioRoot
                anchors.fill: parent
                focus: true

                Keys.onEscapePressed: ap.close()
                Keys.onDigit1Pressed: ap.activeTab = "output"
                Keys.onDigit2Pressed: ap.activeTab = "apps"
                Keys.onDigit3Pressed: ap.activeTab = "input"

                MouseArea {
                    anchors.fill: parent
                    onClicked: ap.close()
                }

                // Sculpted obsidian panel matching NotifyCenter aesthetic
                Rectangle {
                    id: panel
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: ap.topMargin
                    anchors.rightMargin: 12
                    width: 344
                    height: Math.min(parent.height - ap.topMargin - 24, contentCol.implicitHeight + 40)
                    radius: ap.panelRadius
                    color: "#EA09090C"
                    border.width: 1
                    border.color: "#1BFFFFFF"
                    opacity: 0
                    transform: Translate { id: panelSlide; y: -10 }

                    Component.onCompleted: opacity = 1

                    Behavior on opacity {
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }

                    NumberAnimation {
                        target: panelSlide
                        property: "y"
                        from: -10
                        to: 0
                        duration: 190
                        easing.type: Easing.OutExpo
                        running: true
                    }

                    MouseArea {
                        anchors.fill: parent
                    }

                    ColumnLayout {
                        id: contentCol
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: 20
                        spacing: 14

                        // ── 1. EDITORIAL HERO READOUT (MATCHES NOTIFYCENTER TYPOGRAPHY) ──
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 14

                                // Large tabular volume readout
                                Row {
                                    spacing: 2
                                    Layout.alignment: Qt.AlignVCenter

                                    Text {
                                        text: audioWin.sinkMuted ? "00" : ap.padPct(ap.safePct(audioWin.activeSink))
                                        color: audioWin.sinkMuted ? "#4a4743" : "#f4f1ea"
                                        font.family: "Inter"
                                        font.pixelSize: 34
                                        font.bold: true
                                    }

                                    Text {
                                        anchors.baseline: parent.children[0].baseline
                                        text: audioWin.sinkMuted ? " MUTE" : "%"
                                        color: audioWin.sinkMuted ? "#dc2626" : "#68655f"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: audioWin.sinkMuted ? 10 : 13
                                        font.bold: audioWin.sinkMuted
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 2

                                    Text {
                                        Layout.fillWidth: true
                                        text: ap.cleanLabel(audioWin.activeSink)
                                        color: "#f4f1ea"
                                        font.family: "Inter"
                                        font.pixelSize: 12
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: ap.deviceKind(audioWin.activeSink) + " · " + (Pipewire.preferredDefaultAudioSink ? "Pinned" : "Auto")
                                        color: "#76726c"
                                        font.family: "Inter"
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }
                                }

                                // Clean borderless mute icon button
                                Rectangle {
                                    width: 30
                                    height: 30
                                    radius: 15
                                    color: muteBtnMa.containsMouse ? "#18FFFFFF" : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: ap.sinkIcon(audioWin.activeSink, audioWin.sinkMuted, ap.safePct(audioWin.activeSink))
                                        color: audioWin.sinkMuted ? "#dc2626" : (muteBtnMa.containsMouse ? "#f4f1ea" : "#9e9a93")
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 16
                                    }

                                    MouseArea {
                                        id: muteBtnMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: ap.toggleNodeMute(audioWin.activeSink)
                                    }
                                }
                            }

                            PrecisionFader {
                                Layout.fillWidth: true
                                value: ap.safeVol(audioWin.activeSink)
                                muted: audioWin.sinkMuted
                                accentColor: ap.accentColor
                                railHeight: 4
                                notchHeight: 12
                                onMoved: function(v) { ap.setNodeVol(audioWin.activeSink, v); }
                            }
                        }

                        // ── 2. MINIMAL UNDERLINE TAB RAIL (ZERO PILL CLUTTER) ──
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 28

                            // Full-width base hairline
                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 1
                                color: "#14FFFFFF"
                            }

                            RowLayout {
                                anchors.fill: parent
                                spacing: 18

                                Repeater {
                                    model: [
                                        { id: "output", label: "Output", count: 0 },
                                        { id: "apps", label: "Apps", count: audioWin.appStreams.length },
                                        { id: "input", label: "Input", count: 0 }
                                    ]
                                    delegate: Item {
                                        required property var modelData
                                        readonly property bool selected: ap.activeTab === modelData.id
                                        implicitWidth: tabLabelRow.implicitWidth
                                        Layout.fillHeight: true

                                        Row {
                                            id: tabLabelRow
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.verticalCenterOffset: -2
                                            spacing: 5

                                            Text {
                                                text: modelData.label
                                                color: selected ? "#f4f1ea" : (tabMa.containsMouse ? "#b6b2aa" : "#68655f")
                                                font.family: "Inter"
                                                font.pixelSize: 11
                                                font.bold: selected
                                            }

                                            Text {
                                                visible: modelData.count > 0
                                                text: String(modelData.count)
                                                color: selected ? ap.accentColor : "#524f4b"
                                                font.family: "Inter"
                                                font.pixelSize: 10
                                                font.bold: true
                                            }
                                        }

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.bottom: parent.bottom
                                            height: 2
                                            color: ap.accentColor
                                            visible: selected
                                        }

                                        MouseArea {
                                            id: tabMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ap.activeTab = modelData.id
                                        }
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                // Quiet borderless Auto reset (matches NotifyCenter "Clear")
                                Text {
                                    visible: (ap.activeTab === "output" && Pipewire.preferredDefaultAudioSink !== null)
                                          || (ap.activeTab === "input" && Pipewire.preferredDefaultAudioSource !== null)
                                    text: "Auto"
                                    color: autoResetMa.containsMouse ? "#f4f1ea" : "#68655f"
                                    font.family: "Inter"
                                    font.pixelSize: 11

                                    MouseArea {
                                        id: autoResetMa
                                        anchors.fill: parent
                                        anchors.margins: -6
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (ap.activeTab === "output")
                                                ap.resetSinkAuto();
                                            else
                                                ap.resetSourceAuto();
                                        }
                                    }
                                }
                            }
                        }

                        // ── 3A. OUTPUT LIST (FLAT, BORDERLESS, 2PX LEFT ACCENT) ──
                        Flickable {
                            visible: ap.activeTab === "output"
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.min(240, sinkCol.implicitHeight)
                            contentHeight: sinkCol.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            ColumnLayout {
                                id: sinkCol
                                width: parent.width
                                spacing: 2

                                Repeater {
                                    model: audioWin.sinks
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool isActive: audioWin.activeSink && audioWin.activeSink.id === modelData.id
                                        readonly property bool rowMuted: modelData.audio ? modelData.audio.muted : false

                                        Layout.fillWidth: true
                                        implicitHeight: 38
                                        radius: 6
                                        color: isActive ? "#10FFFFFF" : (sinkRowMa.containsMouse ? "#0AFFFFFF" : "transparent")

                                        Behavior on color { ColorAnimation { duration: 100 } }

                                        // 2px vertical accent mark (exact NotifyCenter motif)
                                        Rectangle {
                                            visible: isActive
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 2
                                            height: 16
                                            radius: 1
                                            color: ap.accentColor
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 10
                                            spacing: 10

                                            Text {
                                                Layout.preferredWidth: 18
                                                horizontalAlignment: Text.AlignHCenter
                                                text: ap.sinkIcon(modelData, rowMuted, ap.safePct(modelData))
                                                color: isActive ? ap.accentColor : "#5a5752"
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.pixelSize: 14
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: ap.cleanLabel(modelData)
                                                color: isActive ? "#f4f1ea" : (sinkRowMa.containsMouse ? "#d0cbc3" : "#8e8a84")
                                                font.family: "Inter"
                                                font.pixelSize: 12
                                                font.bold: isActive
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                text: rowMuted ? "MUTE" : (ap.safePct(modelData) + "%")
                                                color: rowMuted ? "#dc2626" : (isActive ? "#b6b2aa" : "#524f4b")
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.pixelSize: 10
                                            }
                                        }

                                        MouseArea {
                                            id: sinkRowMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ap.selectSink(modelData)
                                            onWheel: function(w) {
                                                var step = (w.angleDelta.y > 0) ? 0.05 : -0.05;
                                                ap.setNodeVol(modelData, ap.safeVol(modelData) + step);
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ── 3B. APPS LIST (CLEAN INLINE FADERS, HAIRLINE DIVIDERS) ──
                        Item {
                            visible: ap.activeTab === "apps"
                            Layout.fillWidth: true
                            Layout.preferredHeight: audioWin.appStreams.length === 0 ? 72 : Math.min(250, appsCol.implicitHeight)

                            // Quiet empty glyph (matches NotifyCenter)
                            Text {
                                anchors.centerIn: parent
                                visible: audioWin.appStreams.length === 0
                                text: "󰎈"
                                color: "#26FFFFFF"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 26
                            }

                            Flickable {
                                anchors.fill: parent
                                visible: audioWin.appStreams.length > 0
                                contentHeight: appsCol.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds

                                ColumnLayout {
                                    id: appsCol
                                    width: parent.width
                                    spacing: 12

                                    Repeater {
                                        model: audioWin.appStreams
                                        delegate: ColumnLayout {
                                            required property var modelData
                                            required property int index
                                            readonly property bool isMuted: modelData.audio ? modelData.audio.muted : false
                                            readonly property string iconUrl: ap.resolveAppIcon(modelData)
                                            readonly property string sub: ap.appSubtitle(modelData)

                                            Layout.fillWidth: true
                                            spacing: 6

                                            Rectangle {
                                                visible: index > 0
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 1
                                                color: "#10FFFFFF"
                                            }

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 9

                                                IconImage {
                                                    visible: iconUrl !== ""
                                                    source: iconUrl
                                                    implicitSize: 18
                                                    mipmap: true
                                                }

                                                Text {
                                                    visible: iconUrl === ""
                                                    text: "󰎈"
                                                    color: "#76726c"
                                                    font.family: "JetBrainsMono Nerd Font"
                                                    font.pixelSize: 14
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: ap.appTitle(modelData)
                                                        color: isMuted ? "#68655f" : "#f4f1ea"
                                                        font.family: "Inter"
                                                        font.pixelSize: 12
                                                        font.bold: true
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        visible: sub !== ""
                                                        text: sub
                                                        color: "#68655f"
                                                        font.family: "Inter"
                                                        font.pixelSize: 10
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                Text {
                                                    text: isMuted ? "󰝟" : (ap.safePct(modelData) + "%")
                                                    color: isMuted ? "#dc2626" : (appMuteMa.containsMouse ? "#f4f1ea" : "#8e8a84")
                                                    font.family: "JetBrainsMono Nerd Font"
                                                    font.pixelSize: isMuted ? 13 : 11

                                                    MouseArea {
                                                        id: appMuteMa
                                                        anchors.fill: parent
                                                        anchors.margins: -6
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: ap.toggleNodeMute(modelData)
                                                    }
                                                }
                                            }

                                            PrecisionFader {
                                                Layout.fillWidth: true
                                                value: ap.safeVol(modelData)
                                                muted: isMuted
                                                accentColor: ap.accentColor
                                                railHeight: 3
                                                notchHeight: 11
                                                onMoved: function(v) { ap.setNodeVol(modelData, v); }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ── 3C. INPUT (MIC GAIN + FLAT DEVICE LIST — ZERO CAPTURE STREAMS) ──
                        ColumnLayout {
                            visible: ap.activeTab === "input"
                            Layout.fillWidth: true
                            spacing: 10

                            ColumnLayout {
                                visible: audioWin.activeSource !== null
                                Layout.fillWidth: true
                                spacing: 6

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Text {
                                        text: audioWin.srcMuted ? "󰍭" : "󰍬"
                                        color: audioWin.srcMuted ? "#dc2626" : (micMuteMa.containsMouse ? "#f4f1ea" : ap.accentColor)
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 14

                                        MouseArea {
                                            id: micMuteMa
                                            anchors.fill: parent
                                            anchors.margins: -6
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ap.toggleNodeMute(audioWin.activeSource)
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: ap.cleanLabel(audioWin.activeSource)
                                        color: "#f4f1ea"
                                        font.family: "Inter"
                                        font.pixelSize: 12
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        text: audioWin.srcMuted ? "MUTE" : (ap.safePct(audioWin.activeSource) + "%")
                                        color: audioWin.srcMuted ? "#dc2626" : "#8e8a84"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 11
                                    }
                                }

                                PrecisionFader {
                                    Layout.fillWidth: true
                                    value: ap.safeVol(audioWin.activeSource)
                                    muted: audioWin.srcMuted
                                    accentColor: ap.accentColor
                                    railHeight: 3
                                    notchHeight: 11
                                    onMoved: function(v) { ap.setNodeVol(audioWin.activeSource, v); }
                                }
                            }

                            Rectangle {
                                visible: audioWin.activeSource !== null
                                Layout.fillWidth: true
                                Layout.preferredHeight: 1
                                color: "#12FFFFFF"
                            }

                            Flickable {
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.min(180, srcCol.implicitHeight)
                                contentHeight: srcCol.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds

                                ColumnLayout {
                                    id: srcCol
                                    width: parent.width
                                    spacing: 2

                                    Repeater {
                                        model: audioWin.sources
                                        delegate: Rectangle {
                                            required property var modelData
                                            readonly property bool isActive: audioWin.activeSource && audioWin.activeSource.id === modelData.id
                                            readonly property bool rowMuted: modelData.audio ? modelData.audio.muted : false

                                            Layout.fillWidth: true
                                            implicitHeight: 36
                                            radius: 6
                                            color: isActive ? "#10FFFFFF" : (srcRowMa.containsMouse ? "#0AFFFFFF" : "transparent")

                                            Behavior on color { ColorAnimation { duration: 100 } }

                                            Rectangle {
                                                visible: isActive
                                                anchors.left: parent.left
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 2
                                                height: 14
                                                radius: 1
                                                color: ap.accentColor
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 12
                                                anchors.rightMargin: 10
                                                spacing: 10

                                                Text {
                                                    Layout.preferredWidth: 18
                                                    horizontalAlignment: Text.AlignHCenter
                                                    text: rowMuted ? "󰍭" : "󰍬"
                                                    color: isActive ? ap.accentColor : "#5a5752"
                                                    font.family: "JetBrainsMono Nerd Font"
                                                    font.pixelSize: 13
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: ap.cleanLabel(modelData)
                                                    color: isActive ? "#f4f1ea" : (srcRowMa.containsMouse ? "#d0cbc3" : "#8e8a84")
                                                    font.family: "Inter"
                                                    font.pixelSize: 12
                                                    font.bold: isActive
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    text: rowMuted ? "MUTE" : (ap.safePct(modelData) + "%")
                                                    color: rowMuted ? "#dc2626" : (isActive ? "#b6b2aa" : "#524f4b")
                                                    font.family: "JetBrainsMono Nerd Font"
                                                    font.pixelSize: 10
                                                }
                                            }

                                            MouseArea {
                                                id: srcRowMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: ap.selectSource(modelData)
                                                onWheel: function(w) {
                                                    var step = (w.angleDelta.y > 0) ? 0.05 : -0.05;
                                                    ap.setNodeVol(modelData, ap.safeVol(modelData) + step);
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
