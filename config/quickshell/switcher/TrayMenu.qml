import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

Item {
    id: tm

    property string themeId: "sumi-ink"
    property color accentColor: "#dc2626"
    property color fgOnAccent: "#ffffff"
    property color bgColor: "#E80A0A0D"
    property color borderColor: "#1FFFFFFF"
    property int panelRadius: 12
    property int topMargin: 46

    property bool open: false
    property var activeItem: null
    property var currentMenu: null
    property var menuStack: []
    property var titleStack: []
    property int anchorX: 1600

    readonly property bool isSumi: themeId === "sumi-ink"
    readonly property int cardRadius: isSumi ? 2 : Math.min(panelRadius, 14)
    readonly property int rowRadius: isSumi ? 2 : 8

    readonly property color surfaceBg: {
        if (themeId === "sumi-ink") return "#F209090B";
        if (themeId === "kintsugi") return "#F20B0B0F";
        if (themeId === "nordic") return "#F20F131A";
        if (themeId === "matcha") return "#F2111613";
        if (themeId === "terracotta") return "#F2140F0C";
        if (themeId === "yozakura") return "#F20E0B10";
        return "#F20A0A0D";
    }

    readonly property color textPrimary: {
        if (themeId === "kintsugi") return "#ebe9f2";
        if (themeId === "nordic") return "#e6edf5";
        if (themeId === "matcha") return "#e6e2d3";
        if (themeId === "terracotta") return "#f2e9df";
        if (themeId === "yozakura") return "#f5eef2";
        return "#f4f1ea";
    }

    readonly property color textMuted: {
        if (themeId === "kintsugi") return "#7b788a";
        if (themeId === "nordic") return "#7e90a6";
        if (themeId === "matcha") return "#8c968b";
        if (themeId === "terracotta") return "#9c8a7a";
        if (themeId === "yozakura") return "#988290";
        return "#7d7973";
    }

    readonly property color rowHover: {
        if (themeId === "sumi-ink") return "#24DC2626";
        if (themeId === "kintsugi") return "#229A8EC2";
        if (themeId === "nordic") return "#227AA2C4";
        if (themeId === "matcha") return "#228FB596";
        if (themeId === "terracotta") return "#24D97757";
        if (themeId === "yozakura") return "#24DFA3B7";
        return "#1AFFFFFF";
    }

    function openFor(item, xPos) {
        if (!item) return;
        if (tm.open && tm.activeItem === item) {
            tm.close();
            return;
        }
        tm.activeItem = item;
        tm.menuStack = [];
        tm.titleStack = [];
        tm.currentMenu = item.hasMenu ? item.menu : null;
        tm.anchorX = xPos;
        tm.open = true;
    }

    function close() {
        tm.open = false;
        tm.currentMenu = null;
        tm.menuStack = [];
        tm.titleStack = [];
        tm.activeItem = null;
    }

    function cleanLabel(txt) {
        if (!txt) return "";
        return String(txt).replace(/&&/g, "\u0001").replace(/&/g, "").replace(/\u0001/g, "&").trim();
    }

    function isQuitAction(txt) {
        var s = cleanLabel(txt).toLowerCase();
        return s === "quit" || s === "exit" || s.indexOf("quit ") === 0 || s.indexOf("exit ") === 0 || s.indexOf("close ") === 0;
    }

    function itemDisplayTitle() {
        if (!tm.activeItem) return "";
        var t = (tm.activeItem.title || tm.activeItem.tooltipTitle || tm.activeItem.id || "").trim();
        if (!t) return "App";
        return t.charAt(0).toUpperCase() + t.slice(1);
    }

    function fallbackQuit() {
        if (!tm.activeItem) return;
        var raw = (tm.activeItem.id || tm.activeItem.title || "").trim().toLowerCase();
        var safe = raw.replace(/[^a-z0-9._-]/g, "");
        if (safe.length >= 2) {
            quitProc.command = ["pkill", "-TERM", "-i", "-x", safe];
            quitProc.running = true;
        }
        tm.close();
    }

    Process {
        id: quitProc
        running: false
    }

    LazyLoader {
        active: tm.open

        PanelWindow {
            id: menuWin
            property bool _focusReleased: false
            WlrLayershell.namespace: "quickshell-tray-menu"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: menuWin._focusReleased ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            Timer {
                interval: 60
                running: true
                onTriggered: menuWin._focusReleased = true
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            QsMenuOpener {
                id: opener
                menu: tm.currentMenu
            }

            readonly property var rawChildren: (opener.children && opener.children.values) ? opener.children.values : []

            // Click outside to dismiss
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onClicked: tm.close()
            }

            Item {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: tm.close()
            }

            Rectangle {
                id: menuCard
                readonly property int cardW: 236
                readonly property int desiredX: tm.anchorX - Math.round(cardW / 2)
                x: Math.max(10, Math.min(menuWin.width - cardW - 10, desiredX))
                y: tm.topMargin
                width: cardW
                height: Math.min(menuCol.implicitHeight + 14, menuWin.height - tm.topMargin - 20)
                radius: tm.cardRadius
                color: tm.surfaceBg
                border.width: 1
                border.color: tm.borderColor

                // Prevent click-through to backdrop
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                }

                // Entrance animation
                opacity: 0
                scale: 0.96
                transformOrigin: Item.Top
                Component.onCompleted: {
                    opacity = 1;
                    scale = 1.0;
                }
                Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 7
                    contentWidth: width
                    contentHeight: menuCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: menuCol
                        width: parent.width
                        spacing: 2

                        // Header: App name OR Back button for submenus
                        Rectangle {
                            width: parent.width
                            height: 28
                            radius: tm.rowRadius
                            color: (tm.menuStack.length > 0 && hdrMa.containsMouse) ? tm.rowHover : "transparent"

                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 7

                                Text {
                                    visible: tm.menuStack.length > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "‹"
                                    color: tm.accentColor
                                    font.family: "Inter"
                                    font.pixelSize: 15
                                    font.bold: true
                                }

                                IconImage {
                                    visible: tm.menuStack.length === 0 && status === Image.Ready
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: (tm.activeItem && tm.activeItem.icon) ? tm.activeItem.icon : ""
                                    implicitSize: 14
                                    mipmap: true
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 28
                                    text: tm.menuStack.length > 0
                                        ? tm.titleStack[tm.titleStack.length - 1]
                                        : tm.itemDisplayTitle()
                                    color: tm.menuStack.length > 0 ? tm.textPrimary : tm.textMuted
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                    font.bold: true
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: hdrMa
                                anchors.fill: parent
                                enabled: tm.menuStack.length > 0
                                hoverEnabled: enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    var prevStack = tm.menuStack.slice(0, tm.menuStack.length - 1);
                                    var prevTitles = tm.titleStack.slice(0, tm.titleStack.length - 1);
                                    var target = tm.menuStack[tm.menuStack.length - 1];
                                    tm.menuStack = prevStack;
                                    tm.titleStack = prevTitles;
                                    tm.currentMenu = target;
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width - 8
                            anchors.horizontalCenter: parent.horizontalCenter
                            height: 1
                            color: "#14FFFFFF"
                        }

                        // Native DBusMenu entries
                        Repeater {
                            model: menuWin.rawChildren

                            delegate: Item {
                                id: entryDelegate
                                readonly property var entry: modelData
                                readonly property bool isSep: entry ? entry.isSeparator : false
                                readonly property bool isEnabled: entry ? entry.enabled : false
                                readonly property bool hasSub: entry ? entry.hasChildren : false
                                readonly property string labelText: entry ? tm.cleanLabel(entry.text) : ""
                                readonly property bool isQuit: tm.isQuitAction(labelText)
                                readonly property bool isChecked: entry && entry.buttonType !== QsMenuButtonType.None && entry.checkState === Qt.Checked

                                visible: entry !== null && (isSep || labelText !== "")
                                width: menuCol.width
                                height: visible ? (isSep ? 9 : 30) : 0

                                // Separator line
                                Rectangle {
                                    visible: entryDelegate.isSep
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    height: 1
                                    color: "#14FFFFFF"
                                }

                                // Menu action row
                                Rectangle {
                                    visible: !entryDelegate.isSep
                                    anchors.fill: parent
                                    radius: tm.rowRadius
                                    color: {
                                        if (!entryDelegate.isEnabled) return "transparent";
                                        if (entryMa.containsMouse) {
                                            return entryDelegate.isQuit ? "#2EDC2626" : tm.rowHover;
                                        }
                                        return "transparent";
                                    }
                                    Behavior on color { ColorAnimation { duration: 100 } }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 9
                                        anchors.rightMargin: 9
                                        spacing: 8

                                        // Check / radio indicator (when applicable)
                                        Text {
                                            visible: entryDelegate.entry && entryDelegate.entry.buttonType !== QsMenuButtonType.None
                                            Layout.preferredWidth: 12
                                            text: entryDelegate.isChecked
                                                ? (entryDelegate.entry.buttonType === QsMenuButtonType.RadioButton ? "●" : "✓")
                                                : ""
                                            color: tm.accentColor
                                            font.family: "Inter"
                                            font.pixelSize: 11
                                            font.bold: true
                                            horizontalAlignment: Text.AlignHCenter
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: entryDelegate.labelText
                                            color: {
                                                if (!entryDelegate.isEnabled) return "#52525b";
                                                if (entryDelegate.isQuit && entryMa.containsMouse) return "#fca5a5";
                                                if (entryDelegate.isQuit) return "#e89292";
                                                return tm.textPrimary;
                                            }
                                            font.family: "Inter"
                                            font.pixelSize: 12
                                            font.weight: entryDelegate.isQuit ? Font.Medium : Font.Normal
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            visible: entryDelegate.hasSub
                                            text: "›"
                                            color: tm.textMuted
                                            font.family: "Inter"
                                            font.pixelSize: 14
                                        }
                                    }

                                    MouseArea {
                                        id: entryMa
                                        anchors.fill: parent
                                        enabled: entryDelegate.isEnabled
                                        hoverEnabled: true
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: {
                                            if (!entryDelegate.entry || !entryDelegate.isEnabled) return;
                                            if (entryDelegate.hasSub) {
                                                var nextStack = tm.menuStack.slice();
                                                nextStack.push(tm.currentMenu);
                                                var nextTitles = tm.titleStack.slice();
                                                nextTitles.push(entryDelegate.labelText);
                                                tm.menuStack = nextStack;
                                                tm.titleStack = nextTitles;
                                                tm.currentMenu = entryDelegate.entry;
                                            } else {
                                                entryDelegate.entry.triggered();
                                                tm.close();
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Fallback actions when app exposes no DBusMenu items
                        Column {
                            visible: menuWin.rawChildren.length === 0
                            width: parent.width
                            spacing: 2

                            Rectangle {
                                width: parent.width
                                height: 30
                                radius: tm.rowRadius
                                color: openFallbackMa.containsMouse ? tm.rowHover : "transparent"

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.leftMargin: 9
                                    text: "Open " + tm.itemDisplayTitle()
                                    color: tm.textPrimary
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                }

                                MouseArea {
                                    id: openFallbackMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (tm.activeItem) tm.activeItem.activate();
                                        tm.close();
                                    }
                                }
                            }

                            Rectangle {
                                width: parent.width
                                height: 30
                                radius: tm.rowRadius
                                color: quitFallbackMa.containsMouse ? "#2EDC2626" : "transparent"

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.leftMargin: 9
                                    text: "Quit " + tm.itemDisplayTitle()
                                    color: quitFallbackMa.containsMouse ? "#fca5a5" : "#e89292"
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                MouseArea {
                                    id: quitFallbackMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: tm.fallbackQuit()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
