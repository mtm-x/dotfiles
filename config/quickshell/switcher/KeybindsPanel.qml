import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

Item {
    id: kb

    property string themeId: "sumi-ink"
    property color accentColor: "#f4f1ea"
    property color fgOnAccent: "#09090b"
    property color bgColor: "#EC0A0A0D"
    property color borderColor: "#1EFFFFFF"

    readonly property string uiFont: "Inter"
    readonly property string monoFont: "JetBrainsMono Nerd Font"

    property bool open: false
    property string query: ""
    property string activeCategory: "All"
    property var allBinds: []

    readonly property var categories: ["All", "Shell", "Apps", "Windows", "Workspaces", "Media"]

    readonly property var filteredBinds: {
        var q = kb.query.trim().toLowerCase();
        var cat = kb.activeCategory;
        var out = [];
        for (var i = 0; i < kb.allBinds.length; i++) {
            var b = kb.allBinds[i];
            if (cat !== "All" && b.category !== cat) continue;
            if (q !== "") {
                var hay = (b.combo + " " + b.desc + " " + b.category).toLowerCase();
                if (hay.indexOf(q) === -1) continue;
            }
            out.push(b);
        }
        return out;
    }

    function toggle() {
        if (kb.open) {
            kb.open = false;
            return;
        }
        kb.query = "";
        kb.activeCategory = "All";
        kb.loadBinds();
        kb.open = true;
    }

    function close() {
        kb.open = false;
    }

    function loadBinds() {
        bindsProc.running = false;
        bindsProc.running = true;
    }

    function formatKeyName(k) {
        var map = {
            "slash": "/",
            "question": "?",
            "comma": ",",
            "period": ".",
            "bracketleft": "[",
            "bracketright": "]",
            "Return": "↵",
            "Escape": "Esc",
            "Delete": "Del",
            "BackSpace": "Bksp",
            "Left": "←",
            "Right": "→",
            "Up": "↑",
            "Down": "↓",
            "Print": "PrtSc",
            "mouse:272": "LMB",
            "mouse:273": "RMB",
            "mouse_down": "Scroll ↓",
            "mouse_up": "Scroll ↑",
            "XF86AudioRaiseVolume": "Vol+",
            "XF86AudioLowerVolume": "Vol-",
            "XF86AudioMute": "Mute",
            "XF86AudioMicMute": "MicMute",
            "XF86MonBrightnessUp": "Bright+",
            "XF86MonBrightnessDown": "Bright-",
            "XF86AudioPlay": "Play",
            "XF86AudioPause": "Pause",
            "XF86AudioNext": "Next",
            "XF86AudioPrev": "Prev"
        };
        if (map[k]) return map[k];
        return k;
    }

    function modChips(mask) {
        var chips = [];
        if ((mask & 64) !== 0) chips.push("SUPER");
        if ((mask & 4) !== 0) chips.push("CTRL");
        if ((mask & 8) !== 0) chips.push("ALT");
        if ((mask & 1) !== 0) chips.push("SHIFT");
        return chips;
    }

    function categorize(desc) {
        var d = desc.toLowerCase();
        if (d.indexOf("theme") !== -1 || d.indexOf("bar") !== -1 || d.indexOf("notification") !== -1 ||
            d.indexOf("launcher") !== -1 || d.indexOf("lock") !== -1 || d.indexOf("logout") !== -1 ||
            d.indexOf("power") !== -1 || d.indexOf("wallpaper") !== -1 || d.indexOf("keybind") !== -1 ||
            d.indexOf("switcher") !== -1 || d.indexOf("profile") !== -1 || d.indexOf("exit hyprland") !== -1)
            return "Shell";
        if (d.indexOf("workspace") !== -1 || d.indexOf("scratchpad") !== -1)
            return "Workspaces";
        if (d.indexOf("volume") !== -1 || d.indexOf("mute") !== -1 || d.indexOf("brightness") !== -1 ||
            d.indexOf("media") !== -1 || d.indexOf("snip") !== -1 || d.indexOf("capture") !== -1 ||
            d.indexOf("color picker") !== -1)
            return "Media";
        if (d.indexOf("window") !== -1 || d.indexOf("focus") !== -1 || d.indexOf("resize") !== -1 ||
            d.indexOf("floating") !== -1 || d.indexOf("fullscreen") !== -1 || d.indexOf("group") !== -1 ||
            d.indexOf("split") !== -1 || d.indexOf("pin") !== -1 || d.indexOf("move") !== -1 ||
            d.indexOf("cycle") !== -1 || d.indexOf("hide/restore") !== -1)
            return "Windows";
        return "Apps";
    }

    function parseBinds(raw) {
        if (!raw || raw.trim() === "") return;
        try {
            var arr = JSON.parse(raw);
            var list = [];
            var seen = {};
            var hasWsFocus = false;
            var hasWsMove = false;
            var hasWsSilent = false;

            for (var i = 0; i < arr.length; i++) {
                var b = arr[i];
                if (!b || (b.submap && b.submap !== "")) continue;
                var desc = (b.description || "").trim();
                if (desc === "") continue;

                // Collapse workspace 1..10 into 3 clean summary rows
                if (/^Workspace \d+$/.test(desc)) {
                    if (!hasWsFocus) {
                        hasWsFocus = true;
                        list.push({ chips: ["SUPER", "1..0"], combo: "SUPER + 1..0", desc: "Switch to workspace 1–10", category: "Workspaces" });
                    }
                    continue;
                }
                if (/^Move to workspace \d+$/.test(desc)) {
                    if (!hasWsMove) {
                        hasWsMove = true;
                        list.push({ chips: ["SUPER", "SHIFT", "1..0"], combo: "SUPER + SHIFT + 1..0", desc: "Move window to workspace 1–10", category: "Workspaces" });
                    }
                    continue;
                }
                if (/^Move silently to workspace \d+$/.test(desc)) {
                    if (!hasWsSilent) {
                        hasWsSilent = true;
                        list.push({ chips: ["SUPER", "ALT", "1..0"], combo: "SUPER + ALT + 1..0", desc: "Move silently to workspace 1–10", category: "Workspaces" });
                    }
                    continue;
                }

                // Skip duplicate XF86/F-key hardware mirrors if same description already listed
                var keyStr = kb.formatKeyName(String(b.key || ""));
                var chips = kb.modChips(b.modmask || 0);
                chips.push(keyStr);
                var combo = chips.join(" + ");
                var dedupKey = combo + "|" + desc;
                if (seen[dedupKey]) continue;
                seen[dedupKey] = true;

                list.push({
                    chips: chips,
                    combo: combo,
                    desc: desc,
                    category: kb.categorize(desc)
                });
            }

            // Order by category cleanly
            var order = { "Shell": 0, "Apps": 1, "Windows": 2, "Workspaces": 3, "Media": 4 };
            list.sort(function(a, b) {
                var oa = (order[a.category] !== undefined) ? order[a.category] : 9;
                var ob = (order[b.category] !== undefined) ? order[b.category] : 9;
                if (oa !== ob) return oa - ob;
                return 0;
            });

            kb.allBinds = list;
        } catch (e) {}
    }

    Process {
        id: bindsProc
        running: false
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: kb.parseBinds(this.text)
        }
    }

    // Visual Keybindings Sheet (LazyLoaded = 0 KB idle RAM)
    LazyLoader {
        active: kb.open

        PanelWindow {
            id: kbWin

            property bool _focusReleased: false
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-keybinds"
            WlrLayershell.keyboardFocus: kbWin._focusReleased ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            Timer {
                interval: 60
                running: true
                onTriggered: kbWin._focusReleased = true
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Item {
                id: kbStage
                anchors.fill: parent
                focus: true
                opacity: 0

                Component.onCompleted: {
                    opacity = 1;
                    kbCard.scale = 1.0;
                    kbSearch.forceActiveFocus();
                }

                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                Keys.onEscapePressed: kb.close()
                Keys.onPressed: function(ev) {
                    if (ev.key === Qt.Key_Slash && !kbSearch.activeFocus) {
                        kbSearch.forceActiveFocus();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Q && !kbSearch.activeFocus) {
                        kb.close();
                        ev.accepted = true;
                    } else if ((ev.key === Qt.Key_J || ev.key === Qt.Key_Down) && !kbSearch.activeFocus) {
                        kbGrid.contentY = Math.min(Math.max(0, kbGrid.contentHeight - kbGrid.height), kbGrid.contentY + 64);
                        ev.accepted = true;
                    } else if ((ev.key === Qt.Key_K || ev.key === Qt.Key_Up) && !kbSearch.activeFocus) {
                        kbGrid.contentY = Math.max(0, kbGrid.contentY - 64);
                        ev.accepted = true;
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: "#72040406"

                    MouseArea {
                        anchors.fill: parent
                        onClicked: kb.close()
                    }
                }

                Rectangle {
                    id: kbCard
                    anchors.centerIn: parent
                    width: 940
                    height: 600
                    radius: 18
                    color: kb.bgColor
                    border.width: 1
                    border.color: kb.borderColor
                    clip: true
                    scale: 0.95

                    Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutExpo } }

                    MouseArea {
                        anchors.fill: parent
                        z: -1
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 22
                        spacing: 14

                        // Header: Title + Live Search + Close
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 14

                            Text {
                                text: "Keybindings"
                                color: "#f4f1ea"
                                font.family: kb.uiFont
                                font.pixelSize: 17
                                font.bold: true
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 38
                                radius: 10
                                color: "#0DFFFFFF"
                                border.width: 1
                                border.color: kbSearch.activeFocus ? kb.accentColor : "#16FFFFFF"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Text {
                                        text: "󰍉"
                                        color: "#82828a"
                                        font.family: kb.monoFont
                                        font.pixelSize: 14
                                    }

                                    TextInput {
                                        id: kbSearch
                                        Layout.fillWidth: true
                                        color: "#f4f1ea"
                                        selectionColor: kb.accentColor
                                        selectedTextColor: kb.fgOnAccent
                                        font.family: kb.uiFont
                                        font.pixelSize: 13
                                        clip: true
                                        selectByMouse: true
                                        onTextChanged: kb.query = text
                                        Keys.onEscapePressed: {
                                            if (text !== "") text = "";
                                            else kb.close();
                                        }
                                        Keys.onDownPressed: kbStage.forceActiveFocus()

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: kbSearch.text === ""
                                            text: "Filter shortcuts or descriptions…"
                                            color: "#6e6e78"
                                            font.family: kb.uiFont
                                            font.pixelSize: 13
                                        }
                                    }

                                    Text {
                                        text: String(kb.filteredBinds.length)
                                        color: "#6e6e78"
                                        font.family: kb.monoFont
                                        font.pixelSize: 11
                                    }
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                radius: 9
                                color: kbCloseMa.containsMouse ? "#18FFFFFF" : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: "✕"
                                    color: kbCloseMa.containsMouse ? "#f4f1ea" : "#82828a"
                                    font.family: kb.uiFont
                                    font.pixelSize: 13
                                }

                                MouseArea {
                                    id: kbCloseMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: kb.close()
                                }
                            }
                        }

                        // Category Filter Pills
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: kb.categories

                                delegate: Rectangle {
                                    required property string modelData
                                    readonly property bool active: kb.activeCategory === modelData
                                    Layout.preferredWidth: catTxt.implicitWidth + 22
                                    Layout.preferredHeight: 28
                                    radius: 8
                                    color: active ? kb.accentColor : (catMa.containsMouse ? "#16FFFFFF" : "#0BFFFFFF")
                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    Text {
                                        id: catTxt
                                        anchors.centerIn: parent
                                        text: modelData
                                        color: parent.active ? kb.fgOnAccent : "#a8a49c"
                                        font.family: kb.uiFont
                                        font.pixelSize: 12
                                        font.bold: parent.active
                                    }

                                    MouseArea {
                                        id: catMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            kb.activeCategory = modelData;
                                            kbGrid.contentY = 0;
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }
                        }

                        // 2-Column Visual Keycap Grid
                        GridView {
                            id: kbGrid
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            cellWidth: Math.floor(width / 2)
                            cellHeight: 50
                            model: kb.filteredBinds

                            SlimScrollBar { target: kbGrid }

                            delegate: Item {
                                required property var modelData
                                width: kbGrid.cellWidth
                                height: kbGrid.cellHeight

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.rightMargin: 10
                                    anchors.bottomMargin: 6
                                    radius: 10
                                    color: rowMa.containsMouse ? "#12FFFFFF" : "#08FFFFFF"
                                    border.width: 1
                                    border.color: rowMa.containsMouse ? "#1EFFFFFF" : "#0DFFFFFF"

                                    MouseArea {
                                        id: rowMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        spacing: 10

                                        // Description
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.desc
                                            color: "#e6e2da"
                                            font.family: kb.uiFont
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                        }

                                        // Visual Keycap Chips
                                        Row {
                                            spacing: 4

                                            Repeater {
                                                model: modelData.chips

                                                delegate: Rectangle {
                                                    required property string modelData
                                                    readonly property bool isMod: modelData === "SUPER" || modelData === "SHIFT" || modelData === "CTRL" || modelData === "ALT"
                                                    width: chipTxt.implicitWidth + 12
                                                    height: 24
                                                    radius: 6
                                                    color: isMod ? "#1BFFFFFF" : "#14FFFFFF"
                                                    border.width: 1
                                                    border.color: isMod ? "#2AFFFFFF" : kb.accentColor

                                                    Text {
                                                        id: chipTxt
                                                        anchors.centerIn: parent
                                                        text: modelData
                                                        color: parent.isMod ? "#b8b4ac" : kb.accentColor
                                                        font.family: kb.monoFont
                                                        font.pixelSize: 10
                                                        font.bold: true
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
}
