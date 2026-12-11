import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

Item {
    id: wp

    property color accentColor: "#d4b16a"
    property color accentAlt: "#8a6a32"
    property color accentAura: "#38d4b16a"
    property color fgOnAccent: "#0b0a08"
    property color bgColor: "#E60B0A08"
    property color borderColor: "#2Ed4b16a"
    property int panelRadius: 14

    property bool open: false
    property bool applying: false
    property int currentIndex: 0
    property string activePath: ""
    property var items: []

    property var _buf: []
    property string _curBuf: ""

    function toFileUrl(path) {
        if (!path || path === "") return "";
        return "file://" + path.replace(/%/g, "%25").replace(/#/g, "%23").replace(/\?/g, "%3F");
    }

    function prettyName(path) {
        if (!path) return "";
        var base = path.split("/").pop() || "";
        var dot = base.lastIndexOf(".");
        if (dot > 0) base = base.substring(0, dot);
        return base.replace(/[_-]+/g, " ");
    }

    function toggle() {
        if (wp.open) {
            wp.open = false;
            wp.applying = false;
            return;
        }
        wp.applying = false;
        // Open instantaneously if already cached, and refresh list silently in background
        if (wp.items.length > 0) {
            wp.open = true;
        }
        wp._buf = [];
        wp._curBuf = "";
        listProc.running = true;
    }

    function step(delta) {
        var n = wp.items.length;
        if (n === 0) return;
        wp.currentIndex = (wp.currentIndex + delta + n) % n;
    }

    function jumpRandom() {
        var n = wp.items.length;
        if (n <= 1) return;
        var next = wp.currentIndex;
        for (var tries = 0; tries < 6 && next === wp.currentIndex; tries++) {
            next = Math.floor(Math.random() * n);
        }
        wp.currentIndex = next;
    }

    function applyCurrent() {
        if (wp.applying || wp.items.length === 0) return;
        var item = wp.items[wp.currentIndex];
        if (!item || !item.path) return;

        wp.activePath = item.path;
        wp.applying = true;

        applyProc.command = [
            "sh", "-c",
            "\"$HOME/.config/personal_scripts/wall-apply.sh\" \"$1\"",
            "sh", item.path
        ];
        applyProc.running = true;
        closeAfterApplyTimer.restart();
    }

    Timer {
        id: closeAfterApplyTimer
        interval: 230
        repeat: false
        onTriggered: {
            wp.open = false;
            wp.applying = false;
        }
    }

    Process {
        id: applyProc
        running: false
    }

    Process {
        id: listProc
        running: false
        command: ["sh", "-c", "\"$HOME/.config/personal_scripts/wall-list.sh\""]
        stdout: SplitParser {
            onRead: function(line) {
                var tab = line.indexOf("\t");
                if (tab < 0) return;
                var left = line.substring(0, tab);
                var right = line.substring(tab + 1);
                if (left === "CUR") {
                    wp._curBuf = right;
                } else {
                    wp._buf.push({
                        path: left,
                        thumbUrl: wp.toFileUrl(right),
                        name: wp.prettyName(left)
                    });
                }
            }
        }
        onExited: function() {
            if (wp._buf.length === 0) return;
            var wasOpen = wp.open;
            var changed = (wp._buf.length !== wp.items.length) || (wp._curBuf !== wp.activePath);
            if (!wasOpen || changed) {
                wp.items = wp._buf;
                wp.activePath = wp._curBuf;
                if (!wasOpen) {
                    var startIdx = 0;
                    for (var i = 0; i < wp.items.length; i++) {
                        if (wp.items[i].path === wp.activePath) {
                            startIdx = i;
                            break;
                        }
                    }
                    wp.currentIndex = startIdx;
                    wp.open = true;
                }
            }
        }
    }

    // =====================================================================
    // COVERFLOW WALLPAPER CAROUSEL (LAZYLOADED = 0 KB IDLE RAM)
    // =====================================================================
    LazyLoader {
        active: wp.open

        PanelWindow {
            id: wpWin

            property bool _focusReleased: false
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-wallpicker"
            WlrLayershell.keyboardFocus: wpWin._focusReleased ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            Timer {
                interval: 60
                running: true
                onTriggered: wpWin._focusReleased = true
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Item {
                id: wpStage
                anchors.fill: parent
                focus: true
                opacity: wp.applying ? 0 : 1

                Component.onCompleted: {
                    deckShell.scale = 1.0;
                    wpStage.opacity = 1;
                }

                Behavior on opacity {
                    NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                }

                Keys.onLeftPressed: wp.step(-1)
                Keys.onRightPressed: wp.step(1)
                Keys.onTabPressed: wp.step(1)
                Keys.onBacktabPressed: wp.step(-1)
                Keys.onReturnPressed: wp.applyCurrent()
                Keys.onEnterPressed: wp.applyCurrent()
                Keys.onEscapePressed: wp.open = false
                Keys.onPressed: function(ev) {
                    if (ev.key === Qt.Key_H) {
                        wp.step(-1);
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_L) {
                        wp.step(1);
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Space) {
                        wp.applyCurrent();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_R) {
                        wp.jumpRandom();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Home) {
                        wp.currentIndex = 0;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_End) {
                        wp.currentIndex = Math.max(0, wp.items.length - 1);
                        ev.accepted = true;
                    }
                }

                // Dimmed click-outside scrim
                Rectangle {
                    anchors.fill: parent
                    color: "#72040406"

                    MouseArea {
                        anchors.fill: parent
                        onClicked: wp.open = false
                        onWheel: function(w) {
                            wp.step(w.angleDelta.y > 0 ? -1 : 1);
                        }
                    }
                }

                // Centered Frosted Coverflow Deck
                Rectangle {
                    id: deckShell
                    anchors.centerIn: parent
                    width: Math.min(wpWin.screen.width - 80, 1180)
                    height: 360
                    radius: wp.panelRadius + 4
                    color: wp.bgColor
                    border.width: 1
                    border.color: wp.borderColor
                    scale: wp.applying ? 1.07 : 0.94

                    Behavior on scale {
                        NumberAnimation { duration: 150; easing.type: Easing.OutExpo }
                    }

                    // Theme-synced top crown hairline
                    Rectangle {
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 260
                        height: 2
                        radius: 1
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 0.35; color: wp.accentColor }
                            GradientStop { position: 0.65; color: wp.accentAlt }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }

                    // Absorb clicks + support mouse wheel scrubbing
                    MouseArea {
                        anchors.fill: parent
                        onWheel: function(w) {
                            wp.step(w.angleDelta.y > 0 ? -1 : 1);
                        }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 22
                        anchors.rightMargin: 22
                        anchors.topMargin: 22
                        anchors.bottomMargin: 16
                        spacing: 14

                        // ── COVERFLOW CAROUSEL ──
                        ListView {
                            id: carousel
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            orientation: ListView.Horizontal
                            spacing: -14
                            clip: true
                            interactive: false
                            model: wp.items
                            currentIndex: wp.currentIndex
                            highlightMoveDuration: positioned ? 150 : 0
                            highlightMoveVelocity: -1
                            highlightRangeMode: ListView.StrictlyEnforceRange
                            preferredHighlightBegin: (width - 416) / 2
                            preferredHighlightEnd: (width + 416) / 2
                            cacheBuffer: 840

                            property bool positioned: false

                            function syncInitialPosition() {
                                if (!positioned && width > 0 && count > 0) {
                                    positioned = true;
                                    Qt.callLater(function() {
                                        carousel.positionViewAtIndex(wp.currentIndex, ListView.Center);
                                    });
                                }
                            }

                            onWidthChanged: syncInitialPosition()
                            onCountChanged: syncInitialPosition()
                            Component.onCompleted: Qt.callLater(syncInitialPosition)

                            delegate: Item {
                                id: slot
                                width: 416
                                height: carousel.height

                                readonly property int dist: Math.abs(index - wp.currentIndex)
                                readonly property bool selected: dist === 0
                                readonly property bool isCurrent: modelData.path === wp.activePath

                                z: selected ? 30 : Math.max(1, 20 - dist)

                                Item {
                                    anchors.centerIn: parent
                                    width: 396
                                    height: 248
                                    scale: slot.selected ? 1.0 : (slot.dist === 1 ? 0.84 : 0.72)
                                    opacity: slot.selected ? 1.0 : (slot.dist === 1 ? 0.62 : 0.28)

                                    Behavior on scale {
                                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                                    }
                                    Behavior on opacity {
                                        NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                                    }

                                    // Outer accent glow halo on centered card
                                    Rectangle {
                                        anchors.fill: parent
                                        anchors.margins: -3
                                        radius: wp.panelRadius + 3
                                        color: "transparent"
                                        border.width: slot.selected ? 3 : 0
                                        border.color: wp.accentAura
                                        visible: slot.selected
                                    }

                                    // Card frame + clipped wallpaper thumbnail
                                    ClippingRectangle {
                                        anchors.fill: parent
                                        radius: wp.panelRadius
                                        color: "#0A0A0D"
                                        border.width: slot.selected ? 2 : 1
                                        border.color: slot.selected ? wp.accentColor : "#22FFFFFF"

                                        Image {
                                            anchors.fill: parent
                                            source: modelData.thumbUrl
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            cache: true
                                            smooth: true
                                            sourceSize.width: 400
                                            sourceSize.height: 250
                                        }

                                        // Subtle bottom dark gradient vignette
                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.bottom: parent.bottom
                                            height: 48
                                            gradient: Gradient {
                                                GradientStop { position: 0.0; color: "transparent" }
                                                GradientStop { position: 1.0; color: "#AA050507" }
                                            }
                                        }

                                        // Quiet active dot in top-right if currently applied
                                        Rectangle {
                                            visible: slot.isCurrent
                                            anchors.top: parent.top
                                            anchors.right: parent.right
                                            anchors.margins: 10
                                            width: 8
                                            height: 8
                                            radius: 4
                                            color: wp.accentColor
                                            border.width: 1
                                            border.color: "#AA000000"
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (slot.selected)
                                                wp.applyCurrent();
                                            else
                                                wp.currentIndex = index;
                                        }
                                        onWheel: function(w) {
                                            wp.step(w.angleDelta.y > 0 ? -1 : 1);
                                        }
                                    }
                                }
                            }
                        }

                        // ── MINIMAL FOOTER STRIP (NAME · INDEX · SHUFFLE · TRANSITION) ──
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 6
                            Layout.rightMargin: 6
                            spacing: 12

                            // Wallpaper name
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Rectangle {
                                    visible: wp.items.length > 0 && wp.items[wp.currentIndex].path === wp.activePath
                                    Layout.preferredWidth: 6
                                    Layout.preferredHeight: 6
                                    radius: 3
                                    color: wp.accentColor
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: wp.items.length > 0 ? wp.items[wp.currentIndex].name : ""
                                    color: "#f2ede6"
                                    font.family: "Inter"
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                            }

                            // Quiet counter
                            Text {
                                text: wp.items.length > 0 ? ((wp.currentIndex + 1) + " / " + wp.items.length) : ""
                                color: "#76726c"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                            }

                            // Shuffle button
                            Rectangle {
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 28
                                radius: 9
                                color: shufMa.containsMouse ? wp.accentColor : "#12FFFFFF"

                                Behavior on color { ColorAnimation { duration: 130 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰒟"
                                    color: shufMa.containsMouse ? wp.fgOnAccent : "#b6b2aa"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                }

                                MouseArea {
                                    id: shufMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: wp.jumpRandom()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
