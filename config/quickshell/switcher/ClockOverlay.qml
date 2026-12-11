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
    property bool pickerOpen: false
    property int pickerIndex: 0
    property string clockStyle: "minimal" // minimal | stacked | flip | analog | editorial | orbit | word

    readonly property var styles: [
        { id: "minimal",   num: "01", name: "Minimal" },
        { id: "stacked",   num: "02", name: "Stacked" },
        { id: "flip",      num: "03", name: "Flip" },
        { id: "analog",    num: "04", name: "Analog" },
        { id: "editorial", num: "05", name: "Editorial" },
        { id: "orbit",     num: "06", name: "Orbit" },
        { id: "word",      num: "07", name: "Word" }
    ]

    function wordClockLines(h24, m) {
        var hrs = ["TWELVE", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE", "TEN", "ELEVEN"];
        var curH = hrs[h24 % 12];
        var nextH = hrs[(h24 + 1) % 12];
        var r = Math.round(m / 5) * 5;
        if (r === 60) return { line1: "IT IS", line2: nextH, line3: "O'CLOCK" };
        if (r === 0)  return { line1: "IT IS", line2: curH, line3: "O'CLOCK" };
        if (r === 5)  return { line1: "IT IS FIVE", line2: "PAST", line3: curH };
        if (r === 10) return { line1: "IT IS TEN", line2: "PAST", line3: curH };
        if (r === 15) return { line1: "IT IS QUARTER", line2: "PAST", line3: curH };
        if (r === 20) return { line1: "IT IS TWENTY", line2: "PAST", line3: curH };
        if (r === 25) return { line1: "IT IS TWENTY FIVE", line2: "PAST", line3: curH };
        if (r === 30) return { line1: "IT IS HALF", line2: "PAST", line3: curH };
        if (r === 35) return { line1: "IT IS TWENTY FIVE", line2: "TO", line3: nextH };
        if (r === 40) return { line1: "IT IS TWENTY", line2: "TO", line3: nextH };
        if (r === 45) return { line1: "IT IS QUARTER", line2: "TO", line3: nextH };
        if (r === 50) return { line1: "IT IS TEN", line2: "TO", line3: nextH };
        return { line1: "IT IS FIVE", line2: "TO", line3: nextH };
    }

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

    function openPicker() {
        if (clk.pickerOpen) {
            clk.pickerOpen = false;
            return;
        }
        clk.open = false;
        var idx = 0;
        for (var i = 0; i < clk.styles.length; i++) {
            if (clk.styles[i].id === clk.clockStyle) {
                idx = i;
                break;
            }
        }
        clk.pickerIndex = idx;
        clk.pickerOpen = true;
    }

    function selectPickerIndex(idx) {
        if (idx < 0 || idx >= clk.styles.length) return;
        clk.setStyle(clk.styles[idx].id);
        clk.pickerOpen = false;
    }

    function toggle() {
        if (clk.open) {
            clk.open = false;
            return;
        }
        clk.pickerOpen = false;
        clk.open = true;
    }

    function close() {
        clk.open = false;
        clk.pickerOpen = false;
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

            property bool _focusReleased: false
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-clock"
            WlrLayershell.keyboardFocus: clkWin._focusReleased ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            Timer {
                interval: 60
                running: true
                onTriggered: clkWin._focusReleased = true
            }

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

                    // ── STYLE 06: ORBIT (Chronograph Ring Sweep + Tabular Center) ──
                    Rectangle {
                        visible: clk.clockStyle === "orbit"
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 340
                        height: 340
                        radius: 170
                        color: "#EE0A0A0D"
                        border.width: 1
                        border.color: "#1BFFFFFF"

                        MouseArea {
                            anchors.fill: parent
                            onClicked: clk.use12Hour = !clk.use12Hour
                        }

                        Canvas {
                            id: orbitCanvas
                            anchors.fill: parent
                            property int secVal: clkStage.now.seconds
                            property color ringColor: clk.accentColor
                            onSecValChanged: requestPaint()
                            onRingColorChanged: requestPaint()
                            Component.onCompleted: requestPaint()

                            onPaint: {
                                var ctx = getContext("2d");
                                ctx.clearRect(0, 0, width, height);
                                var cx = width / 2;
                                var cy = height / 2;
                                var r = 142;

                                // Subtle full track
                                ctx.beginPath();
                                ctx.arc(cx, cy, r, 0, Math.PI * 2);
                                ctx.strokeStyle = "rgba(255,255,255,0.09)";
                                ctx.lineWidth = 4;
                                ctx.stroke();

                                // Live seconds orbital arc
                                var frac = Math.max(0.015, secVal / 60.0);
                                var startA = -Math.PI / 2;
                                var endA = startA + frac * Math.PI * 2;
                                ctx.beginPath();
                                ctx.arc(cx, cy, r, startA, endA);
                                ctx.strokeStyle = ringColor;
                                ctx.lineWidth = 4;
                                ctx.lineCap = "round";
                                ctx.stroke();

                                // Leading orb dot
                                var dx = cx + Math.cos(endA) * r;
                                var dy = cy + Math.sin(endA) * r;
                                ctx.beginPath();
                                ctx.arc(dx, dy, 5, 0, Math.PI * 2);
                                ctx.fillStyle = ringColor;
                                ctx.fill();
                            }
                        }

                        // 4 subtle cardinal ticks
                        Repeater {
                            model: 4
                            delegate: Item {
                                anchors.fill: parent
                                rotation: index * 90
                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.topMargin: 12
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 2; height: 7; radius: 1
                                    color: "#44FFFFFF"
                                }
                            }
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: clkStage.now.weekdayUpper
                                color: clk.accentColor
                                font.family: clk.numFont
                                font.pixelSize: 11
                                font.bold: true
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: clkStage.now.hm
                                color: "#f5f5f7"
                                font.family: clk.numFont
                                font.pixelSize: 64
                                font.bold: true
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: clkStage.now.shortDateUpper + "  ·  :" + clkStage.now.sec + (clk.use12Hour ? (" " + clkStage.now.ampm) : "")
                                color: "#8a8a93"
                                font.family: clk.numFont
                                font.pixelSize: 12
                            }
                        }
                    }

                    // ── STYLE 07: WORD (Swiss Typographic QLOCKTWO Word-Clock) ──
                    Rectangle {
                        visible: clk.clockStyle === "word"
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 520
                        height: 276
                        radius: 20
                        color: "#EE0A0A0D"
                        border.width: 1
                        border.color: "#1BFFFFFF"

                        readonly property var wLines: clk.wordClockLines(clkStage.now.hours, clkStage.now.minutes)

                        MouseArea {
                            anchors.fill: parent
                            onClicked: clk.use12Hour = !clk.use12Hour
                        }

                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 64
                            spacing: 12

                            Text {
                                text: parent.parent.wLines.line1
                                color: "#787882"
                                font.family: clk.uiFont
                                font.pixelSize: 22
                                font.weight: Font.Medium
                                font.letterSpacing: 3
                            }

                            Text {
                                text: parent.parent.wLines.line2
                                color: clk.accentColor
                                font.family: clk.uiFont
                                font.pixelSize: 42
                                font.weight: Font.Bold
                                font.letterSpacing: 4
                            }

                            Text {
                                text: parent.parent.wLines.line3
                                color: "#f5f5f7"
                                font.family: clk.uiFont
                                font.pixelSize: 42
                                font.weight: Font.Bold
                                font.letterSpacing: 4
                            }

                            Rectangle {
                                width: parent.width
                                height: 1
                                color: "#1AFFFFFF"
                            }

                            Row {
                                spacing: 14

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: clkStage.now.hm + ":" + clkStage.now.sec + (clk.use12Hour ? (" " + clkStage.now.ampm) : "")
                                    color: clk.accentColor
                                    font.family: clk.numFont
                                    font.pixelSize: 13
                                    font.bold: true
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: clkStage.now.weekdayUpper + " · " + clkStage.now.shortDateUpper
                                    color: "#7a7a84"
                                    font.family: clk.numFont
                                    font.pixelSize: 12
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =====================================================================
    // 2. VISUAL 5-CARD CLOCK STYLE PICKER (SUPER + SHIFT + C — 0 KB IDLE)
    // =====================================================================
    LazyLoader {
        active: clk.pickerOpen

        PanelWindow {
            id: clkPickerWin

            property bool _focusReleased: false
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-clock"
            WlrLayershell.keyboardFocus: clkPickerWin._focusReleased ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            Timer {
                interval: 60
                running: true
                onTriggered: clkPickerWin._focusReleased = true
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Item {
                id: cpStage
                anchors.fill: parent
                focus: true
                opacity: 0

                Component.onCompleted: {
                    opacity = 1;
                    cpDeck.scale = 1.0;
                }

                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                Keys.onEscapePressed: clk.pickerOpen = false
                Keys.onLeftPressed: clk.pickerIndex = (clk.pickerIndex + clk.styles.length - 1) % clk.styles.length
                Keys.onRightPressed: clk.pickerIndex = (clk.pickerIndex + 1) % clk.styles.length
                Keys.onTabPressed: clk.pickerIndex = (clk.pickerIndex + 1) % clk.styles.length
                Keys.onReturnPressed: clk.selectPickerIndex(clk.pickerIndex)
                Keys.onEnterPressed: clk.selectPickerIndex(clk.pickerIndex)
                Keys.onPressed: function(ev) {
                    if (ev.key === Qt.Key_H) {
                        clk.pickerIndex = (clk.pickerIndex + clk.styles.length - 1) % clk.styles.length;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_L) {
                        clk.pickerIndex = (clk.pickerIndex + 1) % clk.styles.length;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Space) {
                        clk.selectPickerIndex(clk.pickerIndex);
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_1) { clk.selectPickerIndex(0); ev.accepted = true; }
                    else if (ev.key === Qt.Key_2) { clk.selectPickerIndex(1); ev.accepted = true; }
                    else if (ev.key === Qt.Key_3) { clk.selectPickerIndex(2); ev.accepted = true; }
                    else if (ev.key === Qt.Key_4) { clk.selectPickerIndex(3); ev.accepted = true; }
                    else if (ev.key === Qt.Key_5) { clk.selectPickerIndex(4); ev.accepted = true; }
                    else if (ev.key === Qt.Key_6) { clk.selectPickerIndex(5); ev.accepted = true; }
                    else if (ev.key === Qt.Key_7) { clk.selectPickerIndex(6); ev.accepted = true; }
                }

                Rectangle {
                    anchors.fill: parent
                    color: "#78040406"

                    MouseArea {
                        anchors.fill: parent
                        onClicked: clk.pickerOpen = false
                    }
                }

                Rectangle {
                    id: cpDeck
                    anchors.centerIn: parent
                    width: Math.min(clkPickerWin.width - 72, 1420)
                    height: 230
                    radius: 16
                    color: "#E80A0A0D"
                    border.width: 1
                    border.color: "#1CFFFFFF"
                    scale: 0.94

                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutExpo } }

                    MouseArea { anchors.fill: parent }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 10

                        Repeater {
                            model: clk.styles

                            delegate: Rectangle {
                                id: cCard
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                readonly property bool selected: index === clk.pickerIndex
                                readonly property bool isCurrent: modelData.id === clk.clockStyle

                                radius: 12
                                color: selected ? "#FF151519" : "#CC0E0E12"
                                border.width: selected ? 2 : 1
                                border.color: selected ? clk.accentColor : "#18FFFFFF"
                                scale: selected ? 1.015 : 0.985

                                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                Behavior on border.color { ColorAnimation { duration: 140 } }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 11
                                    spacing: 10

                                    // Miniature clock face schematic preview
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 8
                                        color: "#060608"
                                        border.width: 1
                                        border.color: "#16FFFFFF"
                                        clip: true

                                        // 01 Minimal
                                        Column {
                                            visible: modelData.id === "minimal"
                                            anchors.centerIn: parent
                                            spacing: 5

                                            Row {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                spacing: 4
                                                Text {
                                                    text: "14:05"
                                                    color: "#f5f5f7"
                                                    font.family: clk.numFont
                                                    font.pixelSize: 28
                                                    font.bold: true
                                                }
                                                Text {
                                                    anchors.bottom: parent.bottom
                                                    anchors.bottomMargin: 4
                                                    text: "32"
                                                    color: clk.accentColor
                                                    font.family: clk.numFont
                                                    font.pixelSize: 11
                                                }
                                            }
                                            Rectangle {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                width: 68; height: 3; radius: 1; color: "#34FFFFFF"
                                            }
                                        }

                                        // 02 Stacked
                                        Column {
                                            visible: modelData.id === "stacked"
                                            anchors.centerIn: parent
                                            spacing: -4

                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: "14"
                                                color: "#f5f5f7"
                                                font.family: clk.numFont
                                                font.pixelSize: 34
                                                font.bold: true
                                            }
                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: "05"
                                                color: clk.accentColor
                                                font.family: clk.numFont
                                                font.pixelSize: 34
                                                font.bold: true
                                            }
                                        }

                                        // 03 Flip
                                        Row {
                                            visible: modelData.id === "flip"
                                            anchors.centerIn: parent
                                            spacing: 8

                                            Repeater {
                                                model: ["14", "05"]
                                                delegate: Rectangle {
                                                    required property string modelData
                                                    width: 56; height: 48; radius: 7
                                                    color: "#15151B"
                                                    border.width: 1
                                                    border.color: "#24FFFFFF"

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: modelData
                                                        color: "#f5f5f7"
                                                        font.family: clk.numFont
                                                        font.pixelSize: 24
                                                        font.bold: true
                                                    }
                                                    Rectangle {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        anchors.left: parent.left
                                                        anchors.right: parent.right
                                                        height: 2
                                                        color: "#060608"
                                                    }
                                                }
                                            }
                                        }

                                        // 04 Analog
                                        Rectangle {
                                            visible: modelData.id === "analog"
                                            anchors.centerIn: parent
                                            width: 78; height: 78; radius: 39
                                            color: "#111116"
                                            border.width: 1
                                            border.color: "#26FFFFFF"

                                            Repeater {
                                                model: 4
                                                delegate: Item {
                                                    anchors.fill: parent
                                                    rotation: index * 90
                                                    Rectangle {
                                                        anchors.top: parent.top
                                                        anchors.topMargin: 5
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        width: 2; height: 6; radius: 1; color: "#78FFFFFF"
                                                    }
                                                }
                                            }
                                            Item {
                                                anchors.fill: parent
                                                rotation: 310
                                                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 18; width: 3; height: 22; radius: 1; color: "#f5f5f7" }
                                            }
                                            Item {
                                                anchors.fill: parent
                                                rotation: 55
                                                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 11; width: 2; height: 29; radius: 1; color: "#b8b8c0" }
                                            }
                                            Item {
                                                anchors.fill: parent
                                                rotation: 195
                                                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 10; width: 1; height: 32; color: clk.accentColor }
                                            }
                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 6; height: 6; radius: 3; color: clk.accentColor
                                            }
                                        }

                                        // 05 Editorial
                                        Column {
                                            visible: modelData.id === "editorial"
                                            anchors.centerIn: parent
                                            width: parent.width - 28
                                            spacing: 8

                                            Rectangle { width: 52; height: 3; radius: 1; color: "#38FFFFFF" }

                                            Row {
                                                spacing: 3
                                                Text {
                                                    text: "14:05"
                                                    color: "#f5f5f7"
                                                    font.family: clk.numFont
                                                    font.pixelSize: 22
                                                    font.bold: true
                                                }
                                                Text {
                                                    anchors.bottom: parent.bottom
                                                    anchors.bottomMargin: 2
                                                    text: ":32"
                                                    color: clk.accentColor
                                                    font.family: clk.numFont
                                                    font.pixelSize: 12
                                                }
                                            }

                                            Rectangle {
                                                width: parent.width; height: 3; radius: 1; color: "#1EFFFFFF"
                                                Rectangle { width: Math.round(parent.width * 0.62); height: 3; radius: 1; color: clk.accentColor }
                                            }
                                        }

                                        // 06 Orbit
                                        Rectangle {
                                            visible: modelData.id === "orbit"
                                            anchors.centerIn: parent
                                            width: 82; height: 82; radius: 41
                                            color: "#0C0C10"
                                            border.width: 3
                                            border.color: clk.accentColor

                                            Text {
                                                anchors.centerIn: parent
                                                text: "14:05"
                                                color: "#f5f5f7"
                                                font.family: clk.numFont
                                                font.pixelSize: 16
                                                font.bold: true
                                            }
                                        }

                                        // 07 Word
                                        Column {
                                            visible: modelData.id === "word"
                                            anchors.centerIn: parent
                                            spacing: 3

                                            Text {
                                                text: "IT IS"
                                                color: "#767680"
                                                font.family: clk.uiFont
                                                font.pixelSize: 10
                                                font.bold: true
                                                font.letterSpacing: 1
                                            }
                                            Text {
                                                text: "QUARTER"
                                                color: clk.accentColor
                                                font.family: clk.uiFont
                                                font.pixelSize: 14
                                                font.bold: true
                                                font.letterSpacing: 1
                                            }
                                            Text {
                                                text: "PAST TWO"
                                                color: "#f5f5f7"
                                                font.family: clk.uiFont
                                                font.pixelSize: 14
                                                font.bold: true
                                                font.letterSpacing: 1
                                            }
                                        }
                                    }

                                    // Bottom label row
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 7

                                        Text {
                                            text: modelData.num
                                            color: cCard.selected ? clk.accentColor : "#5a5752"
                                            font.family: clk.numFont
                                            font.pixelSize: 11
                                            font.bold: true
                                        }

                                        Text {
                                            text: modelData.name
                                            color: cCard.selected ? "#f4f1ea" : "#9e9a93"
                                            font.family: clk.uiFont
                                            font.pixelSize: 13
                                            font.bold: true
                                        }

                                        Rectangle {
                                            visible: cCard.isCurrent
                                            Layout.preferredWidth: 6
                                            Layout.preferredHeight: 6
                                            radius: 3
                                            color: clk.accentColor
                                        }

                                        Item { Layout.fillWidth: true }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: clk.pickerIndex = index
                                    onClicked: clk.selectPickerIndex(index)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
