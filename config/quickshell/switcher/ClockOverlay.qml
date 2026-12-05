import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

Item {
    id: clk

    property string themeId: "sumi-ink"
    property color borderColor: "#1AFFFFFF"

    readonly property color uiAccent: themeId === "kintsugi" ? "#d4b16a" : "#f5f5f7"
    readonly property string uiFont: "Inter"
    readonly property string numFont: "JetBrainsMono Nerd Font"

    property bool open: false
    property bool use12Hour: false

    function toggle() {
        clk.open = !clk.open;
    }

    function close() {
        clk.open = false;
    }

    SystemClock {
        id: liveClock
        enabled: clk.open
        precision: SystemClock.Seconds
    }

    function parts() {
        var d = liveClock.date || new Date();
        var rawH = d.getHours();
        var suffix = "";
        var h = rawH;
        if (clk.use12Hour) {
            suffix = rawH >= 12 ? "PM" : "AM";
            h = rawH % 12;
            if (h === 0) h = 12;
        }
        var hh = (h < 10 ? "0" : "") + h;
        var mm = (d.getMinutes() < 10 ? "0" : "") + d.getMinutes();
        var ss = (d.getSeconds() < 10 ? "0" : "") + d.getSeconds();
        var days = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
        var months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
        return {
            hm: hh + ":" + mm,
            sec: ss,
            ampm: suffix,
            date: days[d.getDay()] + " · " + months[d.getMonth()] + " " + d.getDate() + ", " + d.getFullYear()
        };
    }

    // Minimal Floating Sculptural Timepiece (LazyLoaded = 0 KB idle RAM)
    LazyLoader {
        active: clk.open

        PanelWindow {
            id: clkWin

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-clock"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Item {
                id: clkStage
                anchors.fill: parent
                focus: true
                opacity: 0

                readonly property var now: clk.parts()

                Component.onCompleted: {
                    opacity = 1;
                    clockCard.scale = 1.0;
                }

                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                Keys.onEscapePressed: clk.close()
                Keys.onPressed: function(ev) {
                    if (ev.key === Qt.Key_Q || ev.key === Qt.Key_Space || ev.key === Qt.Key_Return) {
                        clk.close();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_H) {
                        clk.use12Hour = !clk.use12Hour;
                        ev.accepted = true;
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: "#68040406"

                    MouseArea {
                        anchors.fill: parent
                        onClicked: clk.close()
                    }
                }

                Rectangle {
                    id: clockCard
                    anchors.centerIn: parent
                    width: 520
                    height: 236
                    radius: 24
                    color: "#EE0B0B0E"
                    border.width: 1
                    border.color: "#1BFFFFFF"
                    scale: 0.94

                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutExpo } }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: clk.use12Hour = !clk.use12Hour
                    }

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 14

                        Row {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 12

                            Text {
                                text: clkStage.now.hm
                                color: "#f5f5f7"
                                font.family: clk.numFont
                                font.pixelSize: 96
                                font.weight: Font.Bold
                            }

                            Column {
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 16
                                spacing: 4

                                Text {
                                    text: clkStage.now.sec
                                    color: clk.uiAccent
                                    opacity: 0.78
                                    font.family: clk.numFont
                                    font.pixelSize: 28
                                    font.weight: Font.Medium
                                }

                                Text {
                                    visible: clk.use12Hour
                                    text: clkStage.now.ampm
                                    color: "#71717a"
                                    font.family: clk.uiFont
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: clkStage.now.date
                            color: "#8a8a93"
                            font.family: clk.uiFont
                            font.pixelSize: 15
                            font.weight: Font.Medium
                        }
                    }
                }
            }
        }
    }
}
