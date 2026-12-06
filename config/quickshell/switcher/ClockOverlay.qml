import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

Item {
    id: clk

    property string themeId: "sumi-ink"
    property color accentColor: "#f5f5f7"
    property color fgOnAccent: "#09090b"
    property color borderColor: "#1AFFFFFF"

    readonly property string uiFont: "Inter"
    readonly property string numFont: "JetBrainsMono Nerd Font"

    property bool open: false
    property bool use12Hour: false
    property bool pickerExpanded: false
    property string clockStyle: "minimal" // minimal | stacked | flip | analog | editorial

    readonly property var styles: [
        { id: "minimal",   num: "01", name: "Minimal" },
        { id: "stacked",   num: "02", name: "Stacked" },
        { id: "flip",      num: "03", name: "Flip" },
        { id: "analog",    num: "04", name: "Analog" },
        { id: "editorial", num: "05", name: "Editorial" }
    ]

    Process {
        id: initClockStyle
        running: true
        command: ["sh", "-c", "cat \"$HOME/.config/hypr-themes/clock_style\" 2>/dev/null || echo minimal"]
        stdout: SplitParser {
            onRead: function(line) {
                var s = line.trim();
                for (var i = 0; i < clk.styles.length; i++) {
                    if (clk.styles[i].id === s) {
                        clk.clockStyle = s;
                        break;
                    }
                }
            }
        }
    }

    Process {
        id: saveClockStyle
        running: false
    }

    function setStyle(id) {
        clk.clockStyle = id;
        saveClockStyle.command = [
            "sh", "-c",
            "mkdir -p \"$HOME/.config/hypr-themes\" && printf '%s\\n' \"$1\" > \"$HOME/.config/hypr-themes/clock_style\"",
            "sh", id
        ];
        saveClockStyle.running = true;
    }

    function stepStyle(delta) {
        var idx = 0;
        for (var i = 0; i < clk.styles.length; i++) {
            if (clk.styles[i].id === clk.clockStyle) {
                idx = i;
                break;
            }
        }
        var next = (idx + delta + clk.styles.length) % clk.styles.length;
        clk.setStyle(clk.styles[next].id);
    }

    function activeStyleLabel() {
        for (var i = 0; i < clk.styles.length; i++) {
            if (clk.styles[i].id === clk.clockStyle)
                return clk.styles[i].num + " " + clk.styles[i].name;
        }
        return "01 Minimal";
    }

    function toggle() {
        if (clk.open) {
            clk.open = false;
            clk.pickerExpanded = false;
            return;
        }
        clk.pickerExpanded = false;
        clk.open = true;
    }

    function close() {
        clk.open = false;
        clk.pickerExpanded = false;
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
        var shortDays = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"];
        var months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
        var shortMonths = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"];
        var dayProgress = (rawH * 3600 + d.getMinutes() * 60 + d.getSeconds()) / 86400.0;
        return {
            hh: hh,
            mm: mm,
            hm: hh + ":" + mm,
            sec: ss,
            ampm: suffix,
            hours: rawH % 12,
            minutes: d.getMinutes(),
            seconds: d.getSeconds(),
            weekdayUpper: shortDays[d.getDay()],
            shortDateUpper: shortMonths[d.getMonth()] + " " + (d.getDate() < 10 ? "0" : "") + d.getDate() + " · " + d.getFullYear(),
            date: days[d.getDay()] + " · " + months[d.getMonth()] + " " + d.getDate() + ", " + d.getFullYear(),
            dayProgress: dayProgress
        };
    }

    // 5-Style Floating Sculptural Timepiece (LazyLoaded = 0 KB idle RAM)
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
                    clockHost.scale = 1.0;
                }

                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                Keys.onEscapePressed: clk.close()
                Keys.onLeftPressed: clk.stepStyle(-1)
                Keys.onRightPressed: clk.stepStyle(1)
                Keys.onTabPressed: clk.stepStyle(1)
                Keys.onPressed: function(ev) {
                    if (ev.key === Qt.Key_Q || ev.key === Qt.Key_Space || ev.key === Qt.Key_Return) {
                        clk.close();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_H) {
                        clk.use12Hour = !clk.use12Hour;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_1) { clk.setStyle("minimal"); ev.accepted = true; }
                    else if (ev.key === Qt.Key_2) { clk.setStyle("stacked"); ev.accepted = true; }
                    else if (ev.key === Qt.Key_3) { clk.setStyle("flip"); ev.accepted = true; }
                    else if (ev.key === Qt.Key_4) { clk.setStyle("analog"); ev.accepted = true; }
                    else if (ev.key === Qt.Key_5) { clk.setStyle("editorial"); ev.accepted = true; }
                }

                // Scrim
                Rectangle {
                    anchors.fill: parent
                    color: "#68040406"

                    MouseArea {
                        anchors.fill: parent
                        onClicked: clk.close()
                    }
                }

                Column {
                    id: clockHost
                    anchors.centerIn: parent
                    spacing: 14
                    scale: 0.94

                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutExpo } }

                    // ── STYLE 01: MINIMAL (Clean Horizontal 96px) ──
                    Rectangle {
                        visible: clk.clockStyle === "minimal"
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 520
                        height: 236
                        radius: 24
                        color: "#EE0B0B0E"
                        border.width: 1
                        border.color: "#1BFFFFFF"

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
                                        color: clk.accentColor
                                        opacity: 0.85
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

                    // ── STYLE 02: STACKED (Architectural Vertical Poster) ──
                    Rectangle {
                        visible: clk.clockStyle === "stacked"
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 312
                        height: 360
                        radius: 28
                        color: "#EE0A0A0D"
                        border.width: 1
                        border.color: "#1BFFFFFF"

                        MouseArea {
                            anchors.fill: parent
                            onClicked: clk.use12Hour = !clk.use12Hour
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 2

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: clkStage.now.hh
                                color: "#f5f5f7"
                                font.family: clk.numFont
                                font.pixelSize: 112
                                font.weight: Font.Bold
                                lineHeight: 0.9
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: clkStage.now.mm
                                color: clk.accentColor
                                font.family: clk.numFont
                                font.pixelSize: 112
                                font.weight: Font.Bold
                                lineHeight: 0.9
                            }

                            Item { width: 1; height: 14 }

                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 8

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: clkStage.now.weekdayUpper
                                    color: clk.accentColor
                                    font.family: clk.numFont
                                    font.pixelSize: 12
                                    font.bold: true
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: clkStage.now.shortDateUpper
                                    color: "#8a8a93"
                                    font.family: clk.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: ":" + clkStage.now.sec
                                    color: "#6a6a74"
                                    font.family: clk.numFont
                                    font.pixelSize: 12
                                }
                            }
                        }
                    }

                    // ── STYLE 03: FLIP (Mechanical Split-Flap Clock) ──
                    Rectangle {
                        visible: clk.clockStyle === "flip"
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 544
                        height: 264
                        radius: 24
                        color: "#EE09090C"
                        border.width: 1
                        border.color: "#1BFFFFFF"

                        MouseArea {
                            anchors.fill: parent
                            onClicked: clk.use12Hour = !clk.use12Hour
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 18

                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 18

                                // Hours Split-Flap Tile
                                Rectangle {
                                    width: 210
                                    height: 162
                                    radius: 18
                                    color: "#141419"
                                    border.width: 1
                                    border.color: "#22FFFFFF"

                                    Text {
                                        anchors.centerIn: parent
                                        text: clkStage.now.hh
                                        color: "#f5f5f7"
                                        font.family: clk.numFont
                                        font.pixelSize: 104
                                        font.weight: Font.Bold
                                    }

                                    // Center mechanical split seam
                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 3
                                        color: "#08080A"
                                    }

                                    Text {
                                        visible: clk.use12Hour
                                        anchors.top: parent.top
                                        anchors.left: parent.left
                                        anchors.margins: 12
                                        text: clkStage.now.ampm
                                        color: clk.accentColor
                                        font.family: clk.numFont
                                        font.pixelSize: 11
                                        font.bold: true
                                    }
                                }

                                // Minutes Split-Flap Tile
                                Rectangle {
                                    width: 210
                                    height: 162
                                    radius: 18
                                    color: "#141419"
                                    border.width: 1
                                    border.color: "#22FFFFFF"

                                    Text {
                                        anchors.centerIn: parent
                                        text: clkStage.now.mm
                                        color: "#f5f5f7"
                                        font.family: clk.numFont
                                        font.pixelSize: 104
                                        font.weight: Font.Bold
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 3
                                        color: "#08080A"
                                    }

                                    Text {
                                        anchors.bottom: parent.bottom
                                        anchors.right: parent.right
                                        anchors.margins: 12
                                        text: clkStage.now.sec
                                        color: clk.accentColor
                                        font.family: clk.numFont
                                        font.pixelSize: 13
                                        font.bold: true
                                    }
                                }
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: clkStage.now.date
                                color: "#8a8a93"
                                font.family: clk.uiFont
                                font.pixelSize: 14
                                font.weight: Font.Medium
                            }
                        }
                    }

                    // ── STYLE 04: ANALOG (Braun / Dieter Rams Minimal Dial) ──
                    Rectangle {
                        visible: clk.clockStyle === "analog"
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 332
                        height: 382
                        radius: 28
                        color: "#EE0A0A0D"
                        border.width: 1
                        border.color: "#1BFFFFFF"

                        MouseArea {
                            anchors.fill: parent
                            onClicked: clk.use12Hour = !clk.use12Hour
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 20

                            // Precision 256×256 Analog Dial
                            Rectangle {
                                id: dialFace
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 256
                                height: 256
                                radius: 128
                                color: "#111116"
                                border.width: 1
                                border.color: "#20FFFFFF"

                                // 12 Hour Ticks
                                Repeater {
                                    model: 12
                                    delegate: Item {
                                        anchors.fill: parent
                                        rotation: index * 30

                                        Rectangle {
                                            anchors.top: parent.top
                                            anchors.topMargin: 12
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: (index % 3 === 0) ? 3 : 2
                                            height: (index % 3 === 0) ? 14 : 8
                                            radius: 1
                                            color: (index % 3 === 0) ? "#e4e4e7" : "#4a4a54"
                                        }
                                    }
                                }

                                // Hour Hand
                                Item {
                                    anchors.fill: parent
                                    rotation: (clkStage.now.hours * 30) + (clkStage.now.minutes * 0.5)
                                    Behavior on rotation { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: 64
                                        width: 5
                                        height: 68
                                        radius: 2
                                        color: "#f5f5f7"
                                    }
                                }

                                // Minute Hand
                                Item {
                                    anchors.fill: parent
                                    rotation: (clkStage.now.minutes * 6) + (clkStage.now.seconds * 0.1)
                                    Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: 34
                                        width: 3
                                        height: 98
                                        radius: 2
                                        color: "#d4d4d8"
                                    }
                                }

                                // Second Hand (Theme Accent)
                                Item {
                                    anchors.fill: parent
                                    rotation: clkStage.now.seconds * 6

                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: 26
                                        width: 2
                                        height: 118
                                        radius: 1
                                        color: clk.accentColor
                                    }
                                }

                                // Center Pivot Pin
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 10
                                    height: 10
                                    radius: 5
                                    color: clk.accentColor
                                    border.width: 2
                                    border.color: "#111116"
                                }
                            }

                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 10

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: clkStage.now.hm
                                    color: "#f5f5f7"
                                    font.family: clk.numFont
                                    font.pixelSize: 15
                                    font.bold: true
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: clkStage.now.weekdayUpper + " · " + clkStage.now.shortDateUpper
                                    color: "#8a8a93"
                                    font.family: clk.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }
                            }
                        }
                    }

                    // ── STYLE 05: EDITORIAL (Wide Typographic Bar + Day Progress) ──
                    Rectangle {
                        visible: clk.clockStyle === "editorial"
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 620
                        height: 184
                        radius: 20
                        color: "#EE0A0A0D"
                        border.width: 1
                        border.color: "#1BFFFFFF"

                        MouseArea {
                            anchors.fill: parent
                            onClicked: clk.use12Hour = !clk.use12Hour
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 26
                            spacing: 12

                            RowLayout {
                                Layout.fillWidth: true

                                Text {
                                    text: clkStage.now.weekdayUpper + "  ·  " + clkStage.now.shortDateUpper
                                    color: "#8a8a93"
                                    font.family: clk.numFont
                                    font.pixelSize: 12
                                    font.bold: true
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: Math.round(clkStage.now.dayProgress * 100) + "% OF DAY"
                                    color: clk.accentColor
                                    font.family: clk.numFont
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }

                            Row {
                                spacing: 8

                                Text {
                                    anchors.baseline: edHm.baseline
                                    id: edHm
                                    text: clkStage.now.hm
                                    color: "#f5f5f7"
                                    font.family: clk.numFont
                                    font.pixelSize: 74
                                    font.weight: Font.Bold
                                }

                                Text {
                                    anchors.baseline: edHm.baseline
                                    text: ":" + clkStage.now.sec
                                    color: clk.accentColor
                                    font.family: clk.numFont
                                    font.pixelSize: 38
                                    font.weight: Font.Medium
                                }

                                Text {
                                    visible: clk.use12Hour
                                    anchors.baseline: edHm.baseline
                                    text: " " + clkStage.now.ampm
                                    color: "#71717a"
                                    font.family: clk.uiFont
                                    font.pixelSize: 16
                                    font.bold: true
                                }
                            }

                            // Subtle live day-progress hairline bar
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 3
                                radius: 2
                                color: "#1CFFFFFF"

                                Rectangle {
                                    width: Math.round(parent.width * clkStage.now.dayProgress)
                                    height: parent.height
                                    radius: 2
                                    color: clk.accentColor
                                }
                            }
                        }
                    }

                    // ── CLOCK THEME SELECTOR BUTTON & EXPANDING 5-STYLE PILL BAR ──
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 8

                        // Compact Clock Style Toggle Button
                        Rectangle {
                            width: styleBtnRow.implicitWidth + 24
                            height: 34
                            radius: 17
                            color: (clk.pickerExpanded || styleBtnMa.containsMouse) ? "#EE16161C" : "#D80B0B0E"
                            border.width: 1
                            border.color: clk.pickerExpanded ? clk.accentColor : "#22FFFFFF"
                            Behavior on border.color { ColorAnimation { duration: 140 } }

                            Row {
                                id: styleBtnRow
                                anchors.centerIn: parent
                                spacing: 7

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰥔"
                                    color: clk.accentColor
                                    font.family: clk.numFont
                                    font.pixelSize: 13
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: clk.activeStyleLabel()
                                    color: "#e4e4e7"
                                    font.family: clk.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }
                            }

                            MouseArea {
                                id: styleBtnMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: clk.pickerExpanded = !clk.pickerExpanded
                            }
                        }

                        // Expandable 5-Clock-Theme Picker Strip
                        Rectangle {
                            visible: clk.pickerExpanded
                            width: stylePillsRow.implicitWidth + 12
                            height: 34
                            radius: 17
                            color: "#EA0B0B0E"
                            border.width: 1
                            border.color: "#22FFFFFF"

                            Row {
                                id: stylePillsRow
                                anchors.centerIn: parent
                                spacing: 4

                                Repeater {
                                    model: clk.styles

                                    delegate: Rectangle {
                                        readonly property bool active: modelData.id === clk.clockStyle
                                        width: stTxt.implicitWidth + 18
                                        height: 24
                                        radius: 12
                                        color: active ? clk.accentColor : (stMa.containsMouse ? "#1EFFFFFF" : "transparent")
                                        Behavior on color { ColorAnimation { duration: 130 } }

                                        Text {
                                            id: stTxt
                                            anchors.centerIn: parent
                                            text: modelData.name
                                            color: parent.active ? clk.fgOnAccent : "#b4b4bc"
                                            font.family: clk.uiFont
                                            font.pixelSize: 11
                                            font.bold: parent.active
                                        }

                                        MouseArea {
                                            id: stMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                clk.setStyle(modelData.id);
                                                clk.pickerExpanded = false;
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
