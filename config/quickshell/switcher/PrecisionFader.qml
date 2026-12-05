import QtQuick

Item {
    id: fader

    property real value: 0.0
    property bool muted: false
    property color accentColor: "#dc2626"
    property int railHeight: 4
    property int notchHeight: 14
    signal moved(real newValue)

    implicitHeight: Math.max(22, notchHeight + 8)

    Rectangle {
        id: rail
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: fader.railHeight
        radius: fader.railHeight / 2
        color: "#1BFFFFFF"
        clip: true

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(0, Math.min(parent.width, parent.width * fader.value))
            radius: parent.radius
            color: fader.muted ? "#80dc2626" : fader.accentColor

            Behavior on width {
                enabled: !faderMa.pressed
                NumberAnimation { duration: 60; easing.type: Easing.OutCubic }
            }
        }
    }

    // Crisp vertical hardware notch marker
    Rectangle {
        width: faderMa.pressed ? 3 : 2
        height: faderMa.pressed ? (fader.notchHeight + 2) : fader.notchHeight
        radius: 1
        anchors.verticalCenter: rail.verticalCenter
        x: Math.max(0, Math.min(fader.width - width, fader.width * fader.value - width / 2))
        color: fader.muted ? "#dc2626" : "#f4f1ea"
        opacity: faderMa.containsMouse || faderMa.pressed ? 1.0 : 0.85

        Behavior on height { NumberAnimation { duration: 80 } }
        Behavior on opacity { NumberAnimation { duration: 100 } }
    }

    MouseArea {
        id: faderMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        function emitAt(mx) {
            if (fader.width <= 0) return;
            fader.moved(Math.max(0.0, Math.min(1.0, mx / fader.width)));
        }

        onPressed: function(ev) { emitAt(ev.x); }
        onPositionChanged: function(ev) {
            if (pressed) emitAt(ev.x);
        }
        onWheel: function(w) {
            var step = (w.angleDelta.y > 0) ? 0.05 : -0.05;
            fader.moved(Math.max(0.0, Math.min(1.0, fader.value + step)));
        }
    }
}
