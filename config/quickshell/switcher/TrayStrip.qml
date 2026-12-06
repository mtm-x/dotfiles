import Quickshell
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import QtQuick
import QtQuick.Layouts

Item {
    id: strip

    property color hoverBg: "#18FFFFFF"
    property color activeBg: "#24FFFFFF"
    property color textColor: "#e4e4e7"
    property color accentColor: "#f4f1ea"
    property color dividerColor: "#18FFFFFF"
    property int pillRadius: 8
    property int itemWidth: 24
    property int itemHeight: 24
    property int iconSize: 15
    property int itemSpacing: 2
    property bool showLeadingDivider: true
    property bool fullHeightDivider: false
    property int dividerHeight: 14
    property int horizontalPadding: 4

    signal openMenu(var trayItem, int anchorX)

    readonly property int count: SystemTray.items.values.length
    visible: count > 0

    implicitWidth: count > 0 ? (trayRow.implicitWidth + horizontalPadding * 2 + (showLeadingDivider ? 9 : 0)) : 0
    implicitHeight: itemHeight
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: fullHeightDivider ? -1 : itemHeight
    Layout.fillHeight: fullHeightDivider

    function resolvedIcon(item) {
        if (!item) return "";
        if (item.icon && item.icon !== "") return item.icon;
        var id = (item.id || "").toLowerCase();
        if (id !== "") {
            var p = Quickshell.iconPath(id, true);
            if (p && p !== "") return p;
        }
        return "";
    }

    function fallbackGlyph(item) {
        if (!item) return "•";
        var label = (item.title || item.tooltipTitle || item.id || "").trim();
        return label.length > 0 ? label.charAt(0).toUpperCase() : "•";
    }

    Rectangle {
        visible: strip.showLeadingDivider && strip.count > 0
        anchors.left: parent.left
        anchors.verticalCenter: strip.fullHeightDivider ? undefined : parent.verticalCenter
        anchors.top: strip.fullHeightDivider ? parent.top : undefined
        anchors.bottom: strip.fullHeightDivider ? parent.bottom : undefined
        width: 1
        height: strip.fullHeightDivider ? parent.height : strip.dividerHeight
        color: strip.dividerColor
    }

    Row {
        id: trayRow
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: strip.horizontalPadding + (strip.showLeadingDivider ? 7 : 0)
        spacing: strip.itemSpacing

        Repeater {
            model: SystemTray.items.values

            delegate: Rectangle {
                id: trayBtn
                anchors.verticalCenter: parent.verticalCenter
                width: strip.itemWidth
                height: strip.itemHeight
                radius: strip.pillRadius
                color: trayMa.pressed ? strip.activeBg : (trayMa.containsMouse ? strip.hoverBg : "transparent")
                Behavior on color { ColorAnimation { duration: 130 } }

                readonly property string primarySource: strip.resolvedIcon(modelData)
                readonly property string fallbackIconPath: {
                    if (!modelData) return "";
                    var id = (modelData.id || "").toLowerCase().replace(/[^a-z0-9._-]/g, "");
                    if (!id) return "";
                    return Quickshell.iconPath(id, true) || "";
                }

                IconImage {
                    id: trayIcon
                    anchors.centerIn: parent
                    source: trayBtn.primarySource
                    implicitSize: strip.iconSize
                    mipmap: true
                    visible: status === Image.Ready
                }

                IconImage {
                    id: fallbackIcon
                    anchors.centerIn: parent
                    source: (trayIcon.status !== Image.Ready && trayBtn.fallbackIconPath !== trayBtn.primarySource) ? trayBtn.fallbackIconPath : ""
                    implicitSize: strip.iconSize
                    mipmap: true
                    visible: trayIcon.status !== Image.Ready && status === Image.Ready
                }

                Text {
                    anchors.centerIn: parent
                    visible: trayIcon.status !== Image.Ready && fallbackIcon.status !== Image.Ready
                    text: strip.fallbackGlyph(modelData)
                    color: trayMa.containsMouse ? strip.accentColor : strip.textColor
                    font.family: "Inter"
                    font.pixelSize: 11
                    font.bold: true
                }

                MouseArea {
                    id: trayMa
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    cursorShape: Qt.PointingHandCursor

                    onClicked: function(ev) {
                        if (!modelData) return;
                        var p = trayBtn.mapToItem(null, Math.round(trayBtn.width / 2), trayBtn.height);
                        var ax = Math.round(p.x);
                        if (ev.button === Qt.RightButton) {
                            strip.openMenu(modelData, ax);
                        } else if (ev.button === Qt.MiddleButton) {
                            modelData.secondaryActivate();
                        } else {
                            if (modelData.onlyMenu && modelData.hasMenu) {
                                strip.openMenu(modelData, ax);
                            } else {
                                modelData.activate();
                            }
                        }
                    }

                    onWheel: function(w) {
                        if (!modelData) return;
                        modelData.scroll(w.angleDelta.y, false);
                    }
                }
            }
        }
    }
}
