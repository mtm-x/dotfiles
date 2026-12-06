import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

Item {
    id: osd

    property color accentColor: "#f4f1ea"
    property color bgColor: "#E80A0A0D"
    property color borderColor: "#22FFFFFF"

    property bool mounted: false
    property bool closing: false
    property string kind: "volume" // volume | brightness | mic
    property int value: 0
    property bool muted: false
    property string label: ""
    property int pulseSeq: 0

    function display(k, val, isMuted, lbl) {
        osd.kind = k || "volume";
        osd.value = Math.max(0, Math.min(100, val));
        osd.muted = !!isMuted;
        osd.label = lbl || "";
        osd.closing = false;
        osd.mounted = true;
        osd.pulseSeq++;
        unloadTimer.stop();
        holdTimer.restart();
    }

    Timer {
        id: holdTimer
        interval: 1350
        repeat: false
        onTriggered: {
            osd.closing = true;
            unloadTimer.restart();
        }
    }

    Timer {
        id: unloadTimer
        interval: 210
        repeat: false
        onTriggered: {
            osd.mounted = false;
            osd.closing = false;
        }
    }

    LazyLoader {
        active: osd.mounted

        PanelWindow {
            id: osdWin

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-osd"
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            anchors {
                bottom: true
            }
            margins {
                bottom: 54
            }

            implicitWidth: 336
            implicitHeight: 82

            Item {
                anchors.fill: parent

                Rectangle {
                    id: osdCard
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: osd.closing ? 14 : 0
                    width: osd.label !== "" ? 320 : 300
                    height: osd.label !== "" ? 66 : 54
                    radius: osd.label !== "" ? 22 : 27
                    color: osd.bgColor
                    border.width: 1
                    border.color: osd.muted ? "#55ef4444" : osd.borderColor
                    opacity: 0
                    scale: 0.92

                    readonly property color meterColor: {
                        if (osd.muted) return "#ef4444";
                        if (osd.kind === "brightness") return "#f5efe0";
                        return osd.accentColor;
                    }

                    Component.onCompleted: {
                        opacity = 1;
                        scale = 1.0;
                    }

                    states: State {
                        name: "closing"
                        when: osd.closing
                        PropertyChanges { target: osdCard; opacity: 0; scale: 0.94 }
                    }

                    Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutExpo } }
                    Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 190; easing.type: Easing.OutExpo } }
                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    // Subtle kinetic bump on every step
                    Connections {
                        target: osd
                        function onPulseSeqChanged() {
                            iconPulse.restart();
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 14

                        // Kinetic Icon Badge
                        Rectangle {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            radius: 18
                            color: osd.muted ? "#24ef4444" : "#14FFFFFF"
                            Behavior on color { ColorAnimation { duration: 140 } }

                            Text {
                                id: osdIcon
                                anchors.centerIn: parent
                                text: {
                                    if (osd.kind === "brightness") {
                                        if (osd.value < 35) return "󰃞";
                                        if (osd.value < 70) return "󰃟";
                                        return "󰃠";
                                    }
                                    if (osd.kind === "mic") return osd.muted ? "󰍭" : "󰍬";
                                    if (osd.muted || osd.value === 0) return "󰝟";
                                    if (osd.value < 35) return "󰕿";
                                    if (osd.value < 70) return "󰖀";
                                    return "󰕾";
                                }
                                color: osdCard.meterColor
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 18
                                rotation: osd.kind === "brightness" ? (osd.value * 1.8) : 0

                                Behavior on rotation {
                                    NumberAnimation { duration: 220; easing.type: Easing.OutExpo }
                                }
                                Behavior on color { ColorAnimation { duration: 140 } }

                                SequentialAnimation {
                                    id: iconPulse
                                    NumberAnimation { target: osdIcon; property: "scale"; to: 1.18; duration: 70; easing.type: Easing.OutQuad }
                                    NumberAnimation { target: osdIcon; property: "scale"; to: 1.0; duration: 160; easing.type: Easing.OutBack }
                                }
                            }
                        }

                        // Segmented Wave Meter + Optional Device Label
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: osd.label !== "" ? 5 : 0

                            RowLayout {
                                Layout.fillWidth: true
                                visible: osd.label !== ""
                                spacing: 8

                                Text {
                                    Layout.fillWidth: true
                                    text: osd.label
                                    color: "#9a9aa4"
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: osd.muted ? "MUTE" : (osd.value + "%")
                                    color: osd.muted ? "#ef4444" : "#f5f5f7"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                // 20-Segment Kinetic Wave Meter
                                Row {
                                    Layout.fillWidth: true
                                    height: 20
                                    spacing: osd.label !== "" ? 6 : 5

                                    Repeater {
                                        model: 20

                                        delegate: Item {
                                            readonly property int segThresh: (index + 1) * 5
                                            readonly property bool filled: !osd.muted && osd.value >= segThresh
                                            readonly property bool isLead: filled && (osd.value < segThresh + 5)
                                            readonly property bool isNear: filled && (osd.value < segThresh + 10) && !isLead

                                            width: 5
                                            height: 20

                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: parent.isLead ? 5 : 4
                                                height: parent.isLead ? 19 : (parent.isNear ? 16 : (parent.filled ? 13 : 7))
                                                radius: 2
                                                color: parent.filled ? osdCard.meterColor : "#22FFFFFF"
                                                opacity: parent.filled ? (parent.isLead ? 1.0 : 0.86) : 0.55

                                                Behavior on height {
                                                    NumberAnimation { duration: 150; easing.type: Easing.OutExpo }
                                                }
                                                Behavior on color {
                                                    ColorAnimation { duration: 110 }
                                                }
                                                Behavior on opacity {
                                                    NumberAnimation { duration: 110 }
                                                }
                                            }
                                        }
                                    }
                                }

                                Text {
                                    visible: osd.label === ""
                                    Layout.minimumWidth: 38
                                    horizontalAlignment: Text.AlignRight
                                    text: osd.muted ? "MUTE" : (osd.value + "%")
                                    color: osd.muted ? "#ef4444" : "#f5f5f7"
                                    font.family: "JetBrainsMono Nerd Font"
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
}
