import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

ShellRoot {
    id: root

    property bool open: false
    property int currentIndex: 0
    property var items: []

    function collectWindows() {
        Hyprland.refreshToplevels();
        var list = [];
        var toplevels = Hyprland.toplevels.values;
        for (var i = 0; i < toplevels.length; i++) {
            var t = toplevels[i];
            if (!t || !t.workspace || t.workspace.id <= 0)
                continue;
            var ipc = t.lastIpcObject || {};
            list.push({
                address: t.address,
                title: t.title || ipc.class || "Window",
                appClass: ipc.class || ipc.initialClass || "",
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

        function next(): void {
            root.step(1);
        }

        function prev(): void {
            root.step(-1);
        }

        function commit(): void {
            root.commit();
        }

        function cancel(): void {
            root.cancel();
        }
    }

    // LazyLoader destroys the window and all ScreencopyView streams completely when closed
    LazyLoader {
        active: root.open

        PanelWindow {
            id: overlay

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-switcher"
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            readonly property int cardW: 300
            readonly property int cardH: 210
            readonly property int cardGap: 14
            readonly property int pad: 18
            readonly property int maxVisible: Math.min(root.items.length, 4)

            implicitWidth: Math.min(screen.width - 80, maxVisible * cardW + Math.max(0, maxVisible - 1) * cardGap + pad * 2)
            implicitHeight: cardH + pad * 2 + 28

            Rectangle {
                id: frame
                anchors.fill: parent
                radius: 10
                color: "#E8070709"
                border.width: 1
                border.color: "#22FFFFFF"

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: overlay.pad
                    spacing: 10

                    ListView {
                        id: carousel
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        orientation: ListView.Horizontal
                        spacing: overlay.cardGap
                        clip: true
                        model: root.items
                        currentIndex: root.currentIndex
                        highlightMoveDuration: 150
                        highlightRangeMode: ListView.ApplyRange
                        preferredHighlightBegin: (width - overlay.cardW) / 2
                        preferredHighlightEnd: (width + overlay.cardW) / 2

                        onCurrentIndexChanged: {
                            positionViewAtIndex(currentIndex, ListView.Contain);
                        }

                        delegate: Item {
                            id: cardWrapper
                            width: overlay.cardW
                            height: overlay.cardH

                            readonly property bool isSelected: index === root.currentIndex

                            Rectangle {
                                id: card
                                anchors.fill: parent
                                anchors.margins: isSelected ? 0 : 4
                                radius: 7
                                color: isSelected ? "#FF121218" : "#DD0D0D11"
                                border.width: isSelected ? 2 : 1
                                border.color: isSelected ? "#dc2626" : "#1AFFFFFF"

                                Behavior on anchors.margins {
                                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                                }
                                Behavior on border.color {
                                    ColorAnimation { duration: 120 }
                                }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    spacing: 6

                                    // Top metadata row: workspace badge + title
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Rectangle {
                                            radius: 4
                                            color: isSelected ? "#dc2626" : "#22FFFFFF"
                                            implicitWidth: wsLabel.implicitWidth + 12
                                            implicitHeight: 20

                                            Text {
                                                id: wsLabel
                                                anchors.centerIn: parent
                                                text: "WS " + modelData.wsName
                                                color: isSelected ? "#070709" : "#b8b2aa"
                                                font.family: "CaskaydiaCove Nerd Font"
                                                font.pixelSize: 10
                                                font.bold: true
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.title
                                            color: isSelected ? "#ece7df" : "#8a8580"
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 12
                                            font.bold: isSelected
                                            elide: Text.ElideRight
                                        }
                                    }

                                    // Live window preview via ScreencopyView
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 4
                                        color: "#FF050507"
                                        clip: true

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

                                        Text {
                                            anchors.centerIn: parent
                                            visible: !preview.hasContent
                                            text: modelData.appClass || "..."
                                            color: "#57534e"
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 12
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onEntered: root.currentIndex = index
                                    onClicked: {
                                        root.currentIndex = index;
                                        root.commit();
                                    }
                                }
                            }
                        }
                    }

                    // Bottom hint bar
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: (root.currentIndex + 1) + " / " + root.items.length
                            color: "#dc2626"
                            font.family: "CaskaydiaCove Nerd Font"
                            font.pixelSize: 11
                            font.bold: true
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "TAB next  •  SHIFT+TAB prev  •  release SUPER to switch  •  ESC cancel"
                            color: "#6e6a68"
                            font.family: "CaskaydiaCove Nerd Font"
                            font.pixelSize: 10
                        }
                    }
                }
            }
        }
    }
}
