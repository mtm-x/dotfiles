import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

Item {
    id: cb

    property string themeId: "sumi-ink"
    property color borderColor: "#1AFFFFFF"
    property int panelRadius: 18

    readonly property color uiAccent: themeId === "kintsugi" ? "#9a8ec2" : "#f5f5f7"
    readonly property color uiAccentFg: themeId === "kintsugi" ? "#0b0b0f" : "#09090b"
    readonly property string uiFont: "Inter"
    readonly property string monoFont: "JetBrainsMono Nerd Font"
    readonly property string iconFont: "JetBrainsMono Nerd Font"

    property bool open: false
    property string query: ""
    property int selectedIdx: 0
    property var allItems: []

    readonly property var filteredItems: {
        var q = cb.query.trim().toLowerCase();
        var list = [];
        for (var i = 0; i < cb.allItems.length; i++) {
            var it = cb.allItems[i];
            if (q === "" || it.preview.toLowerCase().indexOf(q) !== -1 || (it.isImage && "image".indexOf(q) !== -1)) {
                list.push(it);
            }
        }
        return list;
    }

    function toFileUrl(path) {
        if (!path || path === "" || path === "null") return "";
        return "file://" + path.replace(/%/g, "%25").replace(/#/g, "%23").replace(/\?/g, "%3F");
    }

    function formatRecorded(rec) {
        if (!rec || rec.length < 19) return "";
        var iso = rec.substring(0, 10) + "T" + rec.substring(11, 19);
        var ts = Date.parse(iso);
        if (isNaN(ts)) return "";
        var diff = Math.max(0, Math.floor((Date.now() - ts) / 1000));
        if (diff < 60) return "now";
        if (diff < 3600) return Math.floor(diff / 60) + "m";
        if (diff < 86400) return Math.floor(diff / 3600) + "h";
        return Math.floor(diff / 86400) + "d";
    }

    function parseHistory(raw) {
        if (!raw || raw.trim() === "") {
            cb.allItems = [];
            return;
        }
        try {
            var data = JSON.parse(raw);
            var arr = (data && data.clipboardHistory) ? data.clipboardHistory : [];
            var pinned = [];
            var regular = [];
            for (var i = 0; i < arr.length; i++) {
                var e = arr[i];
                if (!e) continue;
                var fp = (e.filePath && e.filePath !== "null") ? String(e.filePath) : "";
                var val = String(e.value || "");
                var oneLine = val.replace(/\s+/g, " ").trim();
                var item = {
                    recorded: String(e.recorded || ""),
                    value: val,
                    preview: fp !== "" ? (oneLine !== "" ? oneLine : fp.split("/").pop()) : oneLine,
                    filePath: fp,
                    imageUrl: fp !== "" ? cb.toFileUrl(fp) : "",
                    isImage: fp !== "",
                    pinned: !!e.pinned,
                    age: cb.formatRecorded(String(e.recorded || ""))
                };
                if (item.pinned) pinned.push(item);
                else regular.push(item);
            }
            cb.allItems = pinned.concat(regular);
            if (cb.selectedIdx >= cb.filteredItems.length)
                cb.selectedIdx = Math.max(0, cb.filteredItems.length - 1);
        } catch (err) {
            cb.allItems = [];
        }
    }

    function loadHistory() {
        readProc.running = false;
        readProc.running = true;
    }

    function toggle() {
        if (cb.open) {
            cb.open = false;
            return;
        }
        cb.query = "";
        cb.selectedIdx = 0;
        cb.loadHistory();
        cb.open = true;
    }

    function close() {
        cb.open = false;
    }

    function copyItem(item) {
        if (!item) return;
        cb.open = false;
        if (item.isImage) {
            var ext = item.filePath.toLowerCase();
            var mime = "image/png";
            if (ext.endsWith(".jpg") || ext.endsWith(".jpeg")) mime = "image/jpeg";
            else if (ext.endsWith(".webp")) mime = "image/webp";
            else if (ext.endsWith(".gif")) mime = "image/gif";
            copyProc.command = ["sh", "-c", "wl-copy --type \"$1\" < \"$2\"", "sh", mime, item.filePath];
        } else {
            copyProc.command = ["wl-copy", "--", item.value];
        }
        copyProc.running = true;
    }

    function mutateHistory(action, recorded) {
        mutProc.command = [
            "python3", "-c",
            "import json, os, sys; p = os.path.expanduser('~/.config/clipse/clipboard_history.json'); " +
            "d = json.load(open(p)); h = d.get('clipboardHistory', []); act, rec = sys.argv[1], sys.argv[2]; " +
            "h = ([dict(x, pinned=not x.get('pinned', False)) if x.get('recorded') == rec else x for x in h] if act == 'pin' " +
            "else [x for x in h if x.get('recorded') != rec] if act == 'del' " +
            "else [x for x in h if x.get('pinned', False)]); " +
            "d['clipboardHistory'] = h; tmp = p + '.tmp'; json.dump(d, open(tmp, 'w')); os.replace(tmp, p)",
            action, recorded || ""
        ];
        mutProc.running = true;
    }

    Process {
        id: readProc
        running: false
        command: ["cat", Quickshell.env("HOME") + "/.config/clipse/clipboard_history.json"]
        stdout: StdioCollector {
            onStreamFinished: cb.parseHistory(this.text)
        }
    }

    Process {
        id: copyProc
        running: false
    }

    Process {
        id: mutProc
        running: false
        onExited: cb.loadHistory()
    }

    // Raycast-style Clipboard Palette (LazyLoaded = 0 KB idle RAM)
    LazyLoader {
        active: cb.open

        PanelWindow {
            id: cbWin

            property bool _focusReleased: false
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-clipboard"
            WlrLayershell.keyboardFocus: cbWin._focusReleased ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            Timer {
                interval: 60
                running: true
                onTriggered: cbWin._focusReleased = true
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Item {
                id: cbStage
                anchors.fill: parent
                opacity: 0

                Component.onCompleted: {
                    opacity = 1;
                    paletteCard.scale = 1.0;
                    searchInput.forceActiveFocus();
                }

                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                Rectangle {
                    anchors.fill: parent
                    color: "#70040406"

                    MouseArea {
                        anchors.fill: parent
                        onClicked: cb.close()
                    }
                }

                Rectangle {
                    id: paletteCard
                    anchors.centerIn: parent
                    width: 684
                    height: 560
                    radius: 20
                    color: "#EE0B0B0E"
                    border.width: 1
                    border.color: "#1BFFFFFF"
                    scale: 0.95

                    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutExpo } }

                    MouseArea { anchors.fill: parent }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 14

                        // ── SEARCH BAR + CLEAR ──
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 44
                                radius: 13
                                color: "#12FFFFFF"
                                border.width: 1
                                border.color: searchInput.activeFocus ? "#2EFFFFFF" : "#12FFFFFF"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 10

                                    Text {
                                        text: "󰍉"
                                        color: "#71717a"
                                        font.family: cb.iconFont
                                        font.pixelSize: 16
                                    }

                                    TextInput {
                                        id: searchInput
                                        Layout.fillWidth: true
                                        color: "#f5f5f7"
                                        selectionColor: cb.uiAccent
                                        selectedTextColor: cb.uiAccentFg
                                        font.family: cb.uiFont
                                        font.pixelSize: 14
                                        clip: true
                                        selectByMouse: true
                                        Component.onCompleted: text = cb.query
                                        onTextChanged: {
                                            cb.query = text;
                                            cb.selectedIdx = 0;
                                        }

                                        Keys.onEscapePressed: {
                                            if (text !== "") text = "";
                                            else cb.close();
                                        }
                                        Keys.onDownPressed: {
                                            if (cb.filteredItems.length > 0)
                                                cb.selectedIdx = (cb.selectedIdx + 1) % cb.filteredItems.length;
                                        }
                                        Keys.onUpPressed: {
                                            if (cb.filteredItems.length > 0)
                                                cb.selectedIdx = (cb.selectedIdx + cb.filteredItems.length - 1) % cb.filteredItems.length;
                                        }
                                        Keys.onReturnPressed: {
                                            if (cb.filteredItems.length > 0)
                                                cb.copyItem(cb.filteredItems[cb.selectedIdx]);
                                        }
                                        Keys.onEnterPressed: {
                                            if (cb.filteredItems.length > 0)
                                                cb.copyItem(cb.filteredItems[cb.selectedIdx]);
                                        }
                                        Keys.onPressed: function(ev) {
                                            if ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_P) {
                                                if (cb.filteredItems.length > 0)
                                                    cb.mutateHistory("pin", cb.filteredItems[cb.selectedIdx].recorded);
                                                ev.accepted = true;
                                            } else if (((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_D) || (ev.key === Qt.Key_Delete && searchInput.text === "")) {
                                                if (cb.filteredItems.length > 0)
                                                    cb.mutateHistory("del", cb.filteredItems[cb.selectedIdx].recorded);
                                                ev.accepted = true;
                                            }
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: searchInput.text === ""
                                            text: "Search clipboard…"
                                            color: "#62626a"
                                            font.family: cb.uiFont
                                            font.pixelSize: 14
                                        }
                                    }
                                }
                            }

                            // Clear unpinned
                            Rectangle {
                                visible: cb.allItems.length > 0
                                Layout.preferredWidth: clearLbl.implicitWidth + 22
                                Layout.preferredHeight: 44
                                radius: 13
                                color: clearMa.containsMouse ? "#1EFFFFFF" : "#0DFFFFFF"

                                Text {
                                    id: clearLbl
                                    anchors.centerIn: parent
                                    text: "Clear"
                                    color: clearMa.containsMouse ? "#f5f5f7" : "#8a8a93"
                                    font.family: cb.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                MouseArea {
                                    id: clearMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: cb.mutateHistory("clear", "")
                                }
                            }
                        }

                        // ── EMPTY STATE ──
                        Item {
                            visible: cb.filteredItems.length === 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Column {
                                anchors.centerIn: parent
                                spacing: 8

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "󰅍"
                                    color: "#2CFFFFFF"
                                    font.family: cb.iconFont
                                    font.pixelSize: 30
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: cb.query !== "" ? "No matches" : "Clipboard is empty"
                                    color: "#71717a"
                                    font.family: cb.uiFont
                                    font.pixelSize: 12
                                }
                            }
                        }

                        // ── CLIPBOARD LIST ──
                        ListView {
                            id: clipList
                            visible: cb.filteredItems.length > 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            model: cb.filteredItems
                            currentIndex: cb.selectedIdx
                            spacing: 6
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            SlimScrollBar { target: clipList }

                            delegate: Rectangle {
                                id: clipRow
                                width: clipList.width - (clipList.contentHeight > clipList.height + 1 ? 10 : 0)
                                height: modelData.isImage ? 76 : 62
                                radius: 13

                                readonly property bool isSel: index === cb.selectedIdx || rowHover.containsMouse

                                color: isSel ? "#18FFFFFF" : "#08FFFFFF"
                                border.width: 1
                                border.color: isSel ? "#28FFFFFF" : "transparent"

                                Behavior on color { ColorAnimation { duration: 110 } }
                                Behavior on border.color { ColorAnimation { duration: 110 } }

                                MouseArea {
                                    id: rowHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: cb.selectedIdx = index
                                    onClicked: cb.copyItem(modelData)
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 12
                                    spacing: 13

                                    // Image thumbnail (cache: false frees RAM immediately on close)
                                    ClippingRectangle {
                                        visible: modelData.isImage
                                        Layout.preferredWidth: 80
                                        Layout.preferredHeight: 56
                                        radius: 9
                                        color: "#18181d"

                                        Image {
                                            anchors.fill: parent
                                            source: modelData.imageUrl
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            cache: false
                                            smooth: true
                                            sourceSize.width: 160
                                            sourceSize.height: 112
                                        }
                                    }

                                    // Pin indicator dot / text badge
                                    Rectangle {
                                        visible: !modelData.isImage
                                        Layout.preferredWidth: 34
                                        Layout.preferredHeight: 34
                                        radius: 10
                                        color: modelData.pinned ? cb.uiAccent : "#12FFFFFF"

                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.pinned ? "󰐃" : "󰅍"
                                            color: modelData.pinned ? cb.uiAccentFg : "#8a8a93"
                                            font.family: cb.iconFont
                                            font.pixelSize: 14
                                        }
                                    }

                                    // Preview text
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 3

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.preview
                                            color: clipRow.isSel ? "#f5f5f7" : "#d4d4d8"
                                            font.family: cb.uiFont
                                            font.pixelSize: 14
                                            font.weight: clipRow.isSel ? Font.Medium : Font.Normal
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                        }

                                        Text {
                                            text: (modelData.isImage ? "Image" : (modelData.value.length + " chars")) + (modelData.age !== "" ? (" · " + modelData.age) : "")
                                            color: "#6b6b73"
                                            font.family: cb.uiFont
                                            font.pixelSize: 11
                                        }
                                    }

                                    // Pin toggle button (always mounted so hover never flickers)
                                    Rectangle {
                                        Layout.preferredWidth: 30
                                        Layout.preferredHeight: 30
                                        radius: 15
                                        opacity: (clipRow.isSel || pinMa.containsMouse || modelData.pinned) ? 1.0 : 0.25
                                        color: pinMa.containsMouse ? "#24FFFFFF" : "transparent"

                                        Behavior on opacity { NumberAnimation { duration: 110 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰐃"
                                            color: modelData.pinned ? cb.uiAccent : (pinMa.containsMouse ? "#f5f5f7" : "#8a8a93")
                                            font.family: cb.iconFont
                                            font.pixelSize: 13
                                        }

                                        MouseArea {
                                            id: pinMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: cb.mutateHistory("pin", modelData.recorded)
                                        }
                                    }

                                    // Delete button (always mounted so hover never flickers)
                                    Rectangle {
                                        Layout.preferredWidth: 30
                                        Layout.preferredHeight: 30
                                        radius: 15
                                        opacity: (clipRow.isSel || delMa.containsMouse) ? 1.0 : 0.25
                                        color: delMa.containsMouse ? "#30ef4444" : "transparent"

                                        Behavior on opacity { NumberAnimation { duration: 110 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰆴"
                                            color: delMa.containsMouse ? "#f87171" : "#8a8a93"
                                            font.family: cb.iconFont
                                            font.pixelSize: 13
                                        }

                                        MouseArea {
                                            id: delMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: cb.mutateHistory("del", modelData.recorded)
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
