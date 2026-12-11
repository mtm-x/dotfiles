import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

Item {
    id: np

    property string themeId: "sumi-ink"
    property color accentColor: "#dc2626"
    property color fgOnAccent: "#ffffff"
    property color borderColor: "#1FFFFFFF"
    property int panelRadius: 14

    property bool open: false
    property string activeTab: "scratch" // scratch | work | snippets
    property string noteText: ""
    property bool dirty: false
    property bool copiedFlash: false

    readonly property var tabs: [
        { id: "scratch",  label: "Scratch" },
        { id: "work",     label: "Work" },
        { id: "snippets", label: "Snippets" }
    ]

    readonly property bool isSumi: themeId === "sumi-ink"
    readonly property bool isKintsugi: themeId === "kintsugi"
    readonly property int cardRadius: isSumi ? 4 : Math.min(panelRadius, 16)
    readonly property int innerRadius: isSumi ? 2 : 10

    readonly property color surfaceBg: {
        if (themeId === "sumi-ink") return "#F209090B";
        if (themeId === "kintsugi") return "#F20B0B0F";
        if (themeId === "nordic") return "#F20F131A";
        if (themeId === "matcha") return "#F2111613";
        if (themeId === "terracotta") return "#F2140F0C";
        if (themeId === "yozakura") return "#F20E0B10";
        return "#F20A0A0D";
    }

    function toggle() {
        if (np.open) {
            close();
        } else {
            loadTab(np.activeTab);
            np.open = true;
        }
    }

    function close() {
        if (np.dirty) saveNow();
        np.open = false;
    }

    function switchTab(id) {
        if (id === np.activeTab) return;
        if (np.dirty) saveNow();
        np.activeTab = id;
        loadTab(id);
    }

    property string _readBuf: ""
    function loadTab(id) {
        np._readBuf = "";
        np.dirty = false;
        readProc.running = false;
        readProc.command = [
            "sh", "-c",
            "cat \"$HOME/.config/hypr-themes/notes_" + id + ".md\" 2>/dev/null || true"
        ];
        readProc.running = true;
    }

    function saveNow() {
        np.dirty = false;
        saveProc.running = false;
        saveProc.command = [
            "sh", "-c",
            "mkdir -p \"$HOME/.config/hypr-themes\" && printf '%s' \"$1\" > \"$HOME/.config/hypr-themes/notes_" + np.activeTab + ".md\"",
            "sh", np.noteText
        ];
        saveProc.running = true;
    }

    function copyAll() {
        copyProc.running = false;
        copyProc.command = ["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", np.noteText];
        copyProc.running = true;
        np.copiedFlash = true;
        copiedTimer.restart();
    }

    Timer {
        id: autoSaveTimer
        interval: 650
        repeat: false
        onTriggered: if (np.dirty) np.saveNow()
    }

    Timer {
        id: copiedTimer
        interval: 1200
        repeat: false
        onTriggered: np.copiedFlash = false
    }

    Process {
        id: readProc
        running: false
        stdout: SplitParser {
            splitMarker: ""
            onRead: function(chunk) { np._readBuf += chunk; }
        }
        onExited: {
            np.noteText = np._readBuf;
            np.dirty = false;
        }
    }

    Process { id: saveProc; running: false }
    Process { id: copyProc; running: false }

    // =====================================================================
    // FLOATING QUICK-CAPTURE SCRATCHPAD (LazyLoaded = 0 KB idle RAM)
    // =====================================================================
    LazyLoader {
        active: np.open

        PanelWindow {
            id: notesWin

            property bool _focusReleased: false
            WlrLayershell.namespace: "quickshell-notes"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: notesWin._focusReleased ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            Timer {
                interval: 60
                running: true
                onTriggered: notesWin._focusReleased = true
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Item {
                anchors.fill: parent
                opacity: 0

                Component.onCompleted: {
                    opacity = 1;
                    notesCard.scale = 1.0;
                    editor.forceActiveFocus();
                }

                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                Rectangle {
                    anchors.fill: parent
                    color: "#72040406"
                    MouseArea {
                        anchors.fill: parent
                        onClicked: np.close()
                    }
                }

                Rectangle {
                    id: notesCard
                    anchors.centerIn: parent
                    width: 660
                    height: 440
                    radius: np.cardRadius
                    color: np.surfaceBg
                    border.width: 1
                    border.color: np.borderColor
                    scale: 0.95

                    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutExpo } }

                    MouseArea { anchors.fill: parent }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 12

                        // Top Bar: Tabs + Copy + Saved status
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: np.tabs

                                delegate: Rectangle {
                                    readonly property bool active: np.activeTab === modelData.id
                                    Layout.preferredWidth: tabTxt.implicitWidth + 24
                                    Layout.preferredHeight: 28
                                    radius: np.innerRadius
                                    color: active ? np.accentColor : (tabMa.containsMouse ? "#1AFFFFFF" : "#0EFFFFFF")
                                    border.width: 1
                                    border.color: active ? np.accentColor : "#14FFFFFF"
                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    Text {
                                        id: tabTxt
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        color: parent.active ? np.fgOnAccent : "#b4b0a8"
                                        font.family: "Inter"
                                        font.pixelSize: 12
                                        font.bold: parent.active
                                    }

                                    MouseArea {
                                        id: tabMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            np.switchTab(modelData.id);
                                            editor.forceActiveFocus();
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: np.dirty ? "saving..." : (np.noteText.length + " ch")
                                color: "#6e6a64"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                            }

                            Rectangle {
                                Layout.preferredWidth: copyTxt.implicitWidth + 18
                                Layout.preferredHeight: 26
                                radius: np.innerRadius
                                color: np.copiedFlash ? np.accentColor : (copyMa.containsMouse ? "#1EFFFFFF" : "#10FFFFFF")
                                border.width: 1
                                border.color: "#18FFFFFF"

                                Text {
                                    id: copyTxt
                                    anchors.centerIn: parent
                                    text: np.copiedFlash ? "Copied" : "Copy"
                                    color: np.copiedFlash ? np.fgOnAccent : "#d4d0c8"
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                    font.bold: np.copiedFlash
                                }

                                MouseArea {
                                    id: copyMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: np.copyAll()
                                }
                            }
                        }

                        // Editor Surface
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: np.innerRadius
                            color: "#0C000000"
                            border.width: 1
                            border.color: "#18FFFFFF"

                            Flickable {
                                id: editFlick
                                anchors.fill: parent
                                anchors.margins: 12
                                contentWidth: width
                                contentHeight: Math.max(height, editor.paintedHeight + 20)
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds

                                TextEdit {
                                    id: editor
                                    width: editFlick.width - 10
                                    height: Math.max(editFlick.height, paintedHeight + 20)
                                    color: "#f4f1ea"
                                    selectionColor: np.accentColor
                                    selectedTextColor: np.fgOnAccent
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 13
                                    wrapMode: TextEdit.Wrap
                                    selectByMouse: true

                                    Component.onCompleted: text = np.noteText

                                    Connections {
                                        target: np
                                        function onNoteTextChanged() {
                                            if (editor.text !== np.noteText)
                                                editor.text = np.noteText;
                                        }
                                    }

                                    onCursorRectangleChanged: {
                                        if (cursorRectangle.y < editFlick.contentY) {
                                            editFlick.contentY = cursorRectangle.y;
                                        } else if (cursorRectangle.y + cursorRectangle.height > editFlick.contentY + editFlick.height) {
                                            editFlick.contentY = Math.max(0, cursorRectangle.y + cursorRectangle.height - editFlick.height + 8);
                                        }
                                    }

                                    Text {
                                        visible: editor.text === ""
                                        text: "Quick notes, register addresses, commands, scratchpad..."
                                        color: "#57544f"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 12
                                    }

                                    onTextChanged: {
                                        if (text !== np.noteText) {
                                            np.noteText = text;
                                            np.dirty = true;
                                            autoSaveTimer.restart();
                                        }
                                    }

                                    Keys.onEscapePressed: np.close()
                                }

                                SlimScrollBar { target: editFlick }
                            }
                        }
                    }
                }
            }
        }
    }
}
