import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

ShellRoot {
    id: root

    property bool open: false
    property int currentIndex: 0
    property var items: []

    // OSD state (volume / mic / brightness — shares this process at 0 extra RAM)
    property bool osdOpen: false
    property string osdKind: "volume"
    property int osdValue: 0
    property bool osdMuted: false
    property string osdLabel: ""

    Timer {
        id: osdHideTimer
        interval: 1350
        repeat: false
        onTriggered: root.osdOpen = false
    }

    function showOsd(kind, value, muted, label) {
        root.osdKind = kind;
        root.osdValue = Math.max(0, Math.min(100, value));
        root.osdMuted = muted;
        root.osdLabel = label || "";
        root.osdOpen = true;
        osdHideTimer.restart();
    }

    function resolveIcon(appClass) {
        if (!appClass) return "";
        var entry = DesktopEntries.heuristicLookup(appClass);
        if (entry && entry.icon)
            return Quickshell.iconPath(entry.icon, true);
        return Quickshell.iconPath(appClass.toLowerCase(), true);
    }

    function collectWindows() {
        Hyprland.refreshToplevels();
        var list = [];
        var toplevels = Hyprland.toplevels.values;
        for (var i = 0; i < toplevels.length; i++) {
            var t = toplevels[i];
            if (!t || !t.workspace || t.workspace.id <= 0)
                continue;
            var ipc = t.lastIpcObject || {};
            var appClass = ipc.class || ipc.initialClass || "";
            list.push({
                address: t.address,
                title: t.title || appClass || "Window",
                appClass: appClass,
                iconUrl: resolveIcon(appClass),
                wsId: t.workspace.id,
                wsName: t.workspace.name || String(t.workspace.id),
                focusHistoryID: (ipc.focusHistoryID !== undefined) ? ipc.focusHistoryID : 999,
                wayland: t.wayland
            });
        }
        // Most-Recently-Used order: index 0 is current window, index 1 is previous window
        list.sort(function(a, b) {
            if (a.focusHistoryID !== b.focusHistoryID)
                return a.focusHistoryID - b.focusHistoryID;
            return a.wsId - b.wsId;
        });
        return list;
    }

    function step(delta) {
        if (!root.open) {
            var list = collectWindows();
            if (list.length === 0) {
                resetSubmapProc.running = true;
                return;
            }
            root.items = list;
            root.currentIndex = (list.length > 1) ? ((delta > 0) ? 1 : list.length - 1) : 0;
            root.open = true;
        } else {
            var n = root.items.length;
            if (n === 0) {
                cancel();
                return;
            }
            root.currentIndex = (root.currentIndex + delta + n) % n;
        }
    }

    function commit() {
        if (!root.open) {
            resetSubmapProc.running = true;
            return;
        }
        var idx = root.currentIndex;
        var target = (idx >= 0 && idx < root.items.length) ? root.items[idx] : null;
        root.open = false;
        root.items = [];
        if (target && target.address) {
            var addr = target.address;
            if (!addr.startsWith("0x"))
                addr = "0x" + addr;
            focusProc.command = [
                "hyprctl", "eval",
                "hl.dispatch(hl.dsp.submap('reset')); hl.dispatch(hl.dsp.focus({ window = 'address:" + addr + "' }))"
            ];
            focusProc.running = true;
        } else {
            resetSubmapProc.running = true;
        }
    }

    function cancel() {
        root.open = false;
        root.items = [];
        resetSubmapProc.running = true;
    }

    Process {
        id: focusProc
        running: false
    }

    Process {
        id: resetSubmapProc
        running: false
        command: ["hyprctl", "eval", "hl.dispatch(hl.dsp.submap('reset'))"]
    }

    IpcHandler {
        target: "switcher"

        function next(): void   { root.step(1); }
        function prev(): void   { root.step(-1); }
        function commit(): void { root.commit(); }
        function cancel(): void { root.cancel(); }
    }

    IpcHandler {
        target: "osd"

        function display(kind: string, value: int, muted: bool, label: string): void {
            root.showOsd(kind, value, muted, label);
        }
    }

    LazyLoader {
        active: root.open

        PanelWindow {
            id: overlay

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-switcher"
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            readonly property int cardW: 340
            readonly property int cardH: 236
            readonly property int cardGap: 18
            readonly property int padX: 28
            readonly property int padY: 24
            readonly property int maxVisible: Math.min(root.items.length, 4)

            implicitWidth: Math.min(screen.width - 72, maxVisible * cardW + Math.max(0, maxVisible - 1) * cardGap + padX * 2)
            implicitHeight: cardH + padY * 2 + 26

            Item {
                id: rootAnim
                anchors.fill: parent
                opacity: 0
                scale: 0.94

                Component.onCompleted: {
                    opacity = 1;
                    scale = 1.0;
                }

                Behavior on opacity {
                    NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: 160; easing.type: Easing.OutExpo }
                }

                // Main smoky glass dock
                Rectangle {
                    id: deck
                    anchors.fill: parent
                    radius: 14
                    color: "#DE07070A"
                    border.width: 1
                    border.color: "#1EFFFFFF"

                    // Subtle crimson top light-bar crown
                    Rectangle {
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(parent.width * 0.42, 260)
                        height: 2
                        radius: 1
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 0.5; color: "#dc2626" }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: overlay.padX
                        anchors.rightMargin: overlay.padX
                        anchors.topMargin: overlay.padY
                        anchors.bottomMargin: 16
                        spacing: 14

                        ListView {
                            id: carousel
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            orientation: ListView.Horizontal
                            spacing: overlay.cardGap
                            clip: true
                            interactive: false
                            model: root.items
                            currentIndex: root.currentIndex
                            highlightMoveDuration: 180
                            highlightMoveVelocity: -1
                            highlightRangeMode: root.items.length > 4 ? ListView.ApplyRange : ListView.NoHighlightRange
                            preferredHighlightBegin: (width - overlay.cardW) / 2
                            preferredHighlightEnd: (width + overlay.cardW) / 2

                            delegate: Item {
                                id: cardSlot
                                width: overlay.cardW
                                height: overlay.cardH

                                readonly property bool selected: index === root.currentIndex
                                z: selected ? 10 : 1

                                Item {
                                    id: cardScale
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    scale: cardSlot.selected ? 1.03 : 0.94
                                    opacity: cardSlot.selected ? 1.0 : 0.56

                                    Behavior on scale {
                                        NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
                                    }
                                    Behavior on opacity {
                                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                                    }

                                    // Soft crimson outer aura for the selected card
                                    Rectangle {
                                        anchors.fill: parent
                                        anchors.margins: -3
                                        radius: 13
                                        color: "transparent"
                                        border.width: cardSlot.selected ? 3 : 0
                                        border.color: "#38dc2626"
                                        visible: cardSlot.selected
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 10
                                        color: cardSlot.selected ? "#FF111116" : "#CC0B0B0F"
                                        border.width: cardSlot.selected ? 1.5 : 1
                                        border.color: cardSlot.selected ? "#dc2626" : "#18FFFFFF"

                                        Behavior on border.color {
                                            ColorAnimation { duration: 140 }
                                        }

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            spacing: 8

                                            // Rounded live window preview
                                            ClippingRectangle {
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                radius: 7
                                                color: "#FF050507"

                                                ScreencopyView {
                                                    id: preview
                                                    anchors.centerIn: parent
                                                    live: true
                                                    captureSource: modelData.wayland
                                                    constraintSize: Qt.size(parent.width, parent.height)
                                                    width: {
                                                        if (sourceSize.width <= 0 || sourceSize.height <= 0)
                                                            return parent.width;
                                                        var r = Math.min(parent.width / sourceSize.width, parent.height / sourceSize.height);
                                                        return Math.round(sourceSize.width * r);
                                                    }
                                                    height: {
                                                        if (sourceSize.width <= 0 || sourceSize.height <= 0)
                                                            return parent.height;
                                                        var r = Math.min(parent.width / sourceSize.width, parent.height / sourceSize.height);
                                                        return Math.round(sourceSize.height * r);
                                                    }
                                                }

                                                // Subtle dark bottom vignette for readability
                                                Rectangle {
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.bottom: parent.bottom
                                                    height: 44
                                                    gradient: Gradient {
                                                        GradientStop { position: 0.0; color: "transparent" }
                                                        GradientStop { position: 1.0; color: "#CC050507" }
                                                    }
                                                }

                                                // Floating workspace pill (top-left)
                                                Rectangle {
                                                    anchors.top: parent.top
                                                    anchors.left: parent.left
                                                    anchors.margins: 8
                                                    radius: 5
                                                    color: cardSlot.selected ? "#E6dc2626" : "#B807070A"
                                                    border.width: cardSlot.selected ? 0 : 1
                                                    border.color: "#24FFFFFF"
                                                    implicitWidth: wsText.implicitWidth + 14
                                                    implicitHeight: 22

                                                    Text {
                                                        id: wsText
                                                        anchors.centerIn: parent
                                                        text: (modelData.wsId < 10 ? "0" : "") + modelData.wsName
                                                        color: cardSlot.selected ? "#070709" : "#d4cfc7"
                                                        font.family: "CaskaydiaCove Nerd Font"
                                                        font.pixelSize: 10
                                                        font.bold: true
                                                    }
                                                }

                                                // Fallback center icon if frame not ready yet
                                                IconImage {
                                                    anchors.centerIn: parent
                                                    visible: !preview.hasContent && modelData.iconUrl !== ""
                                                    source: modelData.iconUrl
                                                    implicitSize: 42
                                                    mipmap: true
                                                }
                                            }

                                            // Bottom metadata bar: app icon + title + class
                                            RowLayout {
                                                Layout.fillWidth: true
                                                Layout.leftMargin: 4
                                                Layout.rightMargin: 4
                                                spacing: 9

                                                IconImage {
                                                    visible: modelData.iconUrl !== ""
                                                    source: modelData.iconUrl
                                                    implicitSize: 20
                                                    mipmap: true
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.title
                                                        color: cardSlot.selected ? "#f2ede6" : "#9c9690"
                                                        font.family: "CaskaydiaCove Nerd Font"
                                                        font.pixelSize: 12
                                                        font.bold: cardSlot.selected
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        visible: modelData.appClass !== ""
                                                        text: modelData.appClass
                                                        color: cardSlot.selected ? "#8a8580" : "#5a5652"
                                                        font.family: "CaskaydiaCove Nerd Font"
                                                        font.pixelSize: 10
                                                        elide: Text.ElideRight
                                                    }
                                                }
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.currentIndex = index;
                                                root.commit();
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Minimal indicator dots (no cluttered text footer)
                        Row {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 6

                            Repeater {
                                model: root.items.length
                                delegate: Rectangle {
                                    readonly property bool active: index === root.currentIndex
                                    width: active ? 22 : 6
                                    height: 5
                                    radius: 3
                                    color: active ? "#dc2626" : "#30FFFFFF"

                                    Behavior on width {
                                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                                    }
                                    Behavior on color {
                                        ColorAnimation { duration: 140 }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Sleek Volume / Brightness OSD pill (zero extra RAM, lazy-loaded)
    LazyLoader {
        active: root.osdOpen

        PanelWindow {
            id: osdWin

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-osd"
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            anchors {
                top: true
                right: true
            }
            margins {
                top: 44
                right: 14
            }

            implicitWidth: root.osdLabel !== "" ? 276 : 256
            implicitHeight: root.osdLabel !== "" ? 58 : 46

            Rectangle {
                anchors.fill: parent
                radius: 10
                color: "#E807070A"
                border.width: 1
                border.color: root.osdMuted ? "#33dc2626" : "#1EFFFFFF"

                // Subtle crimson top accent hairline
                Rectangle {
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 84
                    height: 2
                    radius: 1
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 0.5; color: "#dc2626" }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 12

                    Text {
                        text: {
                            if (root.osdKind === "brightness") return "󰃠";
                            if (root.osdKind === "mic") return root.osdMuted ? "󰍭" : "󰍬";
                            if (root.osdMuted || root.osdValue === 0) return "󰝟";
                            if (root.osdValue < 35) return "󰕿";
                            if (root.osdValue < 70) return "󰖀";
                            return "󰕾";
                        }
                        color: root.osdMuted ? "#dc2626" : "#ece7df"
                        font.family: "CaskaydiaCove Nerd Font"
                        font.pixelSize: root.osdLabel !== "" ? 19 : 17
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: root.osdLabel !== "" ? 6 : 0

                        RowLayout {
                            Layout.fillWidth: true
                            visible: root.osdLabel !== ""
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: root.osdLabel
                                color: "#a8a29c"
                                font.family: "CaskaydiaCove Nerd Font"
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }

                            Text {
                                text: root.osdMuted ? "MUTE" : (root.osdValue + "%")
                                color: root.osdMuted ? "#dc2626" : "#ece7df"
                                font.family: "CaskaydiaCove Nerd Font"
                                font.pixelSize: 11
                                font.bold: true
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            Rectangle {
                                Layout.fillWidth: true
                                height: 5
                                radius: 3
                                color: "#22FFFFFF"
                                clip: true

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    radius: 3
                                    width: root.osdMuted ? 0 : Math.round(parent.width * (root.osdValue / 100.0))
                                    color: root.osdKind === "brightness" ? "#ece7df" : "#dc2626"

                                    Behavior on width {
                                        NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
                                    }
                                }
                            }

                            Text {
                                visible: root.osdLabel === ""
                                Layout.minimumWidth: 38
                                horizontalAlignment: Text.AlignRight
                                text: root.osdMuted ? "MUTE" : (root.osdValue + "%")
                                color: root.osdMuted ? "#dc2626" : "#ece7df"
                                font.family: "CaskaydiaCove Nerd Font"
                                font.pixelSize: 12
                                font.bold: true
                            }
                        }
                    }
                }
            }
        }
    }
}
