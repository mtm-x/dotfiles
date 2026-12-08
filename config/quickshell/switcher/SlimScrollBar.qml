import QtQuick

Item {
    id: sb
    required property Flickable target
    property int inset: 4

    parent: target
    x: 0
    y: 0
    width: target.width
    height: target.height
    z: 25

    readonly property real totalContent: target.contentHeight + target.topMargin + target.bottomMargin
    readonly property real minContentY: target.originY - target.topMargin
    readonly property real maxScroll: Math.max(0, totalContent - target.height)
    readonly property bool needsScroll: totalContent > target.height + 1

    readonly property real track: Math.max(1, height - inset * 2)
    readonly property real thumbH: Math.max(24, Math.min(track, target.visibleArea.heightRatio * track))
    readonly property real maxY: Math.max(0, track - thumbH)
    readonly property real ratio: Math.max(0, Math.min(1, target.visibleArea.yPosition / Math.max(0.0001, 1 - target.visibleArea.heightRatio)))
    readonly property real thumbY: inset + ratio * maxY

    property real _animTargetY: 0

    visible: target.visible && needsScroll

    function clampContentY(cy) {
        return Math.max(sb.minContentY, Math.min(sb.minContentY + sb.maxScroll, cy));
    }

    function scrollToThumbY(ty) {
        wheelAnim.stop();
        var clamped = Math.max(0, Math.min(sb.maxY, ty - sb.inset));
        var r = sb.maxY > 0 ? clamped / sb.maxY : 0;
        sb.target.contentY = sb.minContentY + r * sb.maxScroll;
    }

    NumberAnimation {
        id: wheelAnim
        target: sb.target
        property: "contentY"
        duration: 180
        easing.type: Easing.OutCubic
    }

    // Smooth 120fps mouse-wheel scrolling across the entire Flickable (passes through clicks/hovers)
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function(ev) {
            if (!sb.needsScroll) return;
            if (ev.pixelDelta.y !== 0) {
                wheelAnim.stop();
                sb.target.contentY = sb.clampContentY(sb.target.contentY - ev.pixelDelta.y);
            } else if (ev.angleDelta.y !== 0) {
                var step = -(ev.angleDelta.y / 120.0) * 110;
                var base = wheelAnim.running ? sb._animTargetY : sb.target.contentY;
                var dest = sb.clampContentY(base + step);
                sb._animTargetY = dest;
                wheelAnim.stop();
                wheelAnim.from = sb.target.contentY;
                wheelAnim.to = dest;
                wheelAnim.start();
            }
            ev.accepted = true;
        }
    }

    // Interactive right-edge scrollbar strip (10px hit target)
    Item {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: 10

        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 2
            y: sb.thumbY
            width: (ma.containsMouse || ma.pressed) ? 5 : 3
            height: sb.thumbH
            radius: width / 2
            color: ma.pressed ? "#AAFFFFFF" : (ma.containsMouse ? "#77FFFFFF" : "#44FFFFFF")
            opacity: (sb.target.moving || wheelAnim.running || ma.containsMouse || ma.pressed) ? 1.0 : 0.45

            Behavior on width { NumberAnimation { duration: 100 } }
            Behavior on opacity { NumberAnimation { duration: 150 } }
        }

        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor

            property real grabOffset: 0

            onPressed: function(ev) {
                if (ev.y >= sb.thumbY && ev.y <= sb.thumbY + sb.thumbH) {
                    grabOffset = ev.y - sb.thumbY;
                } else {
                    grabOffset = sb.thumbH / 2;
                    sb.scrollToThumbY(ev.y - grabOffset);
                }
            }

            onPositionChanged: function(ev) {
                if (pressed)
                    sb.scrollToThumbY(ev.y - grabOffset);
            }
        }
    }
}
