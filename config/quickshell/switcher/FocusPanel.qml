import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

Item {
    id: fp

    property string themeId: "sumi-ink"
    property color accentColor: "#dc2626"
    property color fgOnAccent: "#09090b"
    property color bgColor: "#E80A0A0D"
    property color borderColor: "#1FFFFFFF"
    property int panelRadius: 14

    signal requestDnd(bool enable)

    property bool open: false

    // Pomodoro state (lives on root Item so countdown continues when panel is closed)
    property string phase: "focus"          // focus | short | long
    property int focusMins: 25
    property int shortMins: 5
    property int longMins: 15
    property int totalSeconds: 25 * 60
    property int remainingSeconds: 25 * 60
    property bool running: false
    property int completedSessions: 0
    property bool autoDnd: true
    property string pinnedTaskId: ""

    // Persistent task list: [{ id, text, done, urgent }]
    property var tasks: []
    property bool tasksLoaded: false

    readonly property bool isSumi: themeId === "sumi-ink"
    readonly property bool isKintsugi: themeId === "kintsugi"
    readonly property int cardRadius: isSumi ? 4 : (isKintsugi ? 6 : Math.min(panelRadius, 16))
    readonly property int innerRadius: isSumi ? 2 : (isKintsugi ? 4 : 10)

    readonly property color surfaceBg: {
        if (themeId === "sumi-ink") return "#F209090B";
        if (themeId === "kintsugi") return "#F20C1011";
        if (themeId === "nordic") return "#F20F131A";
        if (themeId === "matcha") return "#F2111613";
        if (themeId === "terracotta") return "#F2140F0C";
        if (themeId === "yozakura") return "#F20E0B10";
        return "#F20A0A0D";
    }

    readonly property string barLabel: {
        if (!running && remainingSeconds === totalSeconds) return "";
        return formatMMSS(remainingSeconds);
    }

    readonly property bool barActive: running || remainingSeconds < totalSeconds

    readonly property string pinnedTaskText: {
        if (!pinnedTaskId) return "";
        for (var i = 0; i < tasks.length; i++) {
            if (tasks[i].id === pinnedTaskId) return tasks[i].text;
        }
        return "";
    }

    function formatMMSS(sec) {
        var s = Math.max(0, sec);
        var m = Math.floor(s / 60);
        var r = s % 60;
        return (m < 10 ? "0" : "") + m + ":" + (r < 10 ? "0" : "") + r;
    }

    function phaseDuration(p) {
        if (p === "short") return shortMins * 60;
        if (p === "long") return longMins * 60;
        return focusMins * 60;
    }

    function phaseLabel(p) {
        if (p === "short") return "Short Break";
        if (p === "long") return "Long Break";
        return "Focus";
    }

    function setPhase(p) {
        fp.running = false;
        fp.phase = p;
        fp.totalSeconds = phaseDuration(p);
        fp.remainingSeconds = fp.totalSeconds;
    }

    function toggleRun() {
        if (fp.remainingSeconds <= 0) {
            fp.remainingSeconds = fp.totalSeconds;
        }
        fp.running = !fp.running;
        if (fp.autoDnd) {
            fp.requestDnd(fp.running && fp.phase === "focus");
        }
    }

    function resetTimer() {
        fp.running = false;
        fp.totalSeconds = phaseDuration(fp.phase);
        fp.remainingSeconds = fp.totalSeconds;
        if (fp.autoDnd) fp.requestDnd(false);
    }

    function adjustMinutes(delta) {
        if (fp.running) return;
        if (fp.phase === "focus") {
            fp.focusMins = Math.max(5, Math.min(90, fp.focusMins + delta));
        } else if (fp.phase === "short") {
            fp.shortMins = Math.max(1, Math.min(30, fp.shortMins + delta));
        } else {
            fp.longMins = Math.max(5, Math.min(45, fp.longMins + delta));
        }
        fp.totalSeconds = phaseDuration(fp.phase);
        fp.remainingSeconds = fp.totalSeconds;
    }

    function advancePhase(fromCompletion) {
        var wasFocus = (fp.phase === "focus");
        fp.running = false;
        if (wasFocus) {
            if (fromCompletion) fp.completedSessions = fp.completedSessions + 1;
            var nextP = (fp.completedSessions > 0 && fp.completedSessions % 4 === 0) ? "long" : "short";
            fp.phase = nextP;
            if (fp.autoDnd) fp.requestDnd(false);
            if (fromCompletion) {
                notifyDone("Focus complete", "Session #" + fp.completedSessions + " done — take a " + (nextP === "long" ? fp.longMins : fp.shortMins) + "m break.");
            }
        } else {
            fp.phase = "focus";
            if (fromCompletion) {
                notifyDone("Break finished", "Ready for the next " + fp.focusMins + "m focus block.");
            }
        }
        fp.totalSeconds = phaseDuration(fp.phase);
        fp.remainingSeconds = fp.totalSeconds;
    }

    function notifyDone(title, body) {
        notifyProc.running = false;
        notifyProc.command = ["notify-send", "-a", "Focus", "-u", "normal", title, body];
        notifyProc.running = true;
    }

    function toggle() {
        if (!fp.tasksLoaded) loadTasks();
        fp.open = !fp.open;
    }

    function close() {
        fp.open = false;
    }

    // --- Task Persistence (~/.config/hypr-themes/tasks.json) ---
    function loadTasks() {
        loadBuf = "";
        loadTasksProc.running = false;
        loadTasksProc.running = true;
    }

    function saveTasks() {
        var json = JSON.stringify(fp.tasks);
        saveTasksProc.running = false;
        saveTasksProc.command = [
            "sh", "-c",
            "mkdir -p \"$HOME/.config/hypr-themes\" && printf '%s\\n' \"$1\" > \"$HOME/.config/hypr-themes/tasks.json\"",
            "sh", json
        ];
        saveTasksProc.running = true;
    }

    function addTask(rawText) {
        var t = (rawText || "").trim();
        if (!t) return;
        var next = fp.tasks.slice();
        var id = String(Date.now()) + "_" + Math.floor(Math.random() * 1000);
        next.unshift({ id: id, text: t, done: false, urgent: false });
        fp.tasks = next;
        saveTasks();
    }

    function toggleTaskDone(id) {
        var next = [];
        for (var i = 0; i < fp.tasks.length; i++) {
            var item = fp.tasks[i];
            if (item.id === id) {
                next.push({ id: item.id, text: item.text, done: !item.done, urgent: item.urgent });
                if (!item.done && fp.pinnedTaskId === id) fp.pinnedTaskId = "";
            } else {
                next.push(item);
            }
        }
        // Keep open tasks above done tasks
        next.sort(function(a, b) {
            if (a.done !== b.done) return a.done ? 1 : -1;
            if (a.urgent !== b.urgent) return a.urgent ? -1 : 1;
            return 0;
        });
        fp.tasks = next;
        saveTasks();
    }

    function toggleTaskUrgent(id) {
        var next = [];
        for (var i = 0; i < fp.tasks.length; i++) {
            var item = fp.tasks[i];
            if (item.id === id) {
                next.push({ id: item.id, text: item.text, done: item.done, urgent: !item.urgent });
            } else {
                next.push(item);
            }
        }
        next.sort(function(a, b) {
            if (a.done !== b.done) return a.done ? 1 : -1;
            if (a.urgent !== b.urgent) return a.urgent ? -1 : 1;
            return 0;
        });
        fp.tasks = next;
        saveTasks();
    }

    function deleteTask(id) {
        var next = [];
        for (var i = 0; i < fp.tasks.length; i++) {
            if (fp.tasks[i].id !== id) next.push(fp.tasks[i]);
        }
        if (fp.pinnedTaskId === id) fp.pinnedTaskId = "";
        fp.tasks = next;
        saveTasks();
    }

    function clearDoneTasks() {
        var next = [];
        for (var i = 0; i < fp.tasks.length; i++) {
            if (!fp.tasks[i].done) next.push(fp.tasks[i]);
        }
        fp.tasks = next;
        saveTasks();
    }

    function openCount() {
        var c = 0;
        for (var i = 0; i < fp.tasks.length; i++) if (!fp.tasks[i].done) c++;
        return c;
    }

    function doneCount() {
        return fp.tasks.length - openCount();
    }

    Timer {
        id: tickTimer
        interval: 1000
        running: fp.running
        repeat: true
        onTriggered: {
            if (fp.remainingSeconds > 1) {
                fp.remainingSeconds = fp.remainingSeconds - 1;
            } else {
                fp.remainingSeconds = 0;
                fp.advancePhase(true);
            }
        }
    }

    property string loadBuf: ""
    Process {
        id: loadTasksProc
        running: false
        command: ["sh", "-c", "cat \"$HOME/.config/hypr-themes/tasks.json\" 2>/dev/null || echo '[]'"]
        stdout: SplitParser {
            onRead: function(line) { fp.loadBuf += line; }
        }
        onExited: {
            try {
                var parsed = JSON.parse(fp.loadBuf.trim() || "[]");
                if (Array.isArray(parsed)) fp.tasks = parsed;
            } catch (e) {
                fp.tasks = [];
            }
            fp.tasksLoaded = true;
        }
    }

    Process { id: saveTasksProc; running: false }
    Process { id: notifyProc; running: false }

    // =====================================================================
    // FOCUS HUB OVERLAY (LazyLoaded = 0 KB idle RAM)
    // =====================================================================
    LazyLoader {
        active: fp.open

        PanelWindow {
            id: focusWin

            WlrLayershell.namespace: "quickshell-focus"
            WlrLayershell.layer: WlrLayer.Overlay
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
                id: focusStage
                anchors.fill: parent
                focus: true
                opacity: 0

                Component.onCompleted: {
                    opacity = 1;
                    focusCard.scale = 1.0;
                }

                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                Keys.onEscapePressed: fp.close()
                Keys.onPressed: function(ev) {
                    if (taskInput.activeFocus) return;
                    if (ev.key === Qt.Key_Space) { fp.toggleRun(); ev.accepted = true; }
                    else if (ev.key === Qt.Key_R) { fp.resetTimer(); ev.accepted = true; }
                    else if (ev.key === Qt.Key_S) { fp.advancePhase(false); ev.accepted = true; }
                    else if (ev.key === Qt.Key_1) { fp.setPhase("focus"); ev.accepted = true; }
                    else if (ev.key === Qt.Key_2) { fp.setPhase("short"); ev.accepted = true; }
                    else if (ev.key === Qt.Key_3) { fp.setPhase("long"); ev.accepted = true; }
                    else if (ev.key === Qt.Key_N) { taskInput.forceActiveFocus(); ev.accepted = true; }
                }

                // Backdrop click-to-close
                Rectangle {
                    anchors.fill: parent
                    color: "#76040406"
                    MouseArea {
                        anchors.fill: parent
                        onClicked: fp.close()
                    }
                }

                // Split Card: Pomodoro (Left) + Tasks (Right)
                Rectangle {
                    id: focusCard
                    anchors.centerIn: parent
                    width: 780
                    height: 460
                    radius: fp.cardRadius
                    color: fp.surfaceBg
                    border.width: 1
                    border.color: fp.borderColor
                    scale: 0.95

                    Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutExpo } }

                    MouseArea { anchors.fill: parent }

                    RowLayout {
                        anchors.fill: parent
                        spacing: 0

                        // ── LEFT PANE: POMODORO CHRONOGRAPH ──
                        Item {
                            Layout.preferredWidth: 332
                            Layout.fillHeight: true

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 22
                                spacing: 14

                                // Mode selector pills (Focus · Short · Long)
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: [
                                            { id: "focus", label: "Focus" },
                                            { id: "short", label: "Short" },
                                            { id: "long",  label: "Long" }
                                        ]

                                        delegate: Rectangle {
                                            readonly property bool active: fp.phase === modelData.id
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 28
                                            radius: fp.innerRadius
                                            color: active ? fp.accentColor : "#12FFFFFF"
                                            border.width: 1
                                            border.color: active ? fp.accentColor : "#14FFFFFF"
                                            Behavior on color { ColorAnimation { duration: 130 } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData.label
                                                color: parent.active ? fp.fgOnAccent : "#a6a29c"
                                                font.family: "Inter"
                                                font.pixelSize: 12
                                                font.bold: parent.active
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: fp.setPhase(modelData.id)
                                            }
                                        }
                                    }
                                }

                                // Circular Progress Ring + Time Readout
                                Item {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.preferredWidth: 214
                                    Layout.preferredHeight: 214

                                    Canvas {
                                        id: ringCanvas
                                        anchors.fill: parent
                                        property real frac: fp.totalSeconds > 0 ? (1.0 - (fp.remainingSeconds / fp.totalSeconds)) : 0
                                        property color ringCol: fp.accentColor
                                        onFracChanged: requestPaint()
                                        onRingColChanged: requestPaint()
                                        Component.onCompleted: requestPaint()

                                        onPaint: {
                                            var ctx = getContext("2d");
                                            ctx.clearRect(0, 0, width, height);
                                            var cx = width / 2;
                                            var cy = height / 2;
                                            var r = 92;

                                            ctx.beginPath();
                                            ctx.arc(cx, cy, r, 0, Math.PI * 2);
                                            ctx.strokeStyle = "rgba(255,255,255,0.08)";
                                            ctx.lineWidth = 4;
                                            ctx.stroke();

                                            var startA = -Math.PI / 2;
                                            var sweep = Math.max(0.004, frac) * Math.PI * 2;
                                            var endA = startA + sweep;
                                            ctx.beginPath();
                                            ctx.arc(cx, cy, r, startA, endA);
                                            ctx.strokeStyle = ringCol;
                                            ctx.lineWidth = 4;
                                            ctx.lineCap = "round";
                                            ctx.stroke();

                                            var dx = cx + Math.cos(endA) * r;
                                            var dy = cy + Math.sin(endA) * r;
                                            ctx.beginPath();
                                            ctx.arc(dx, dy, 4, 0, Math.PI * 2);
                                            ctx.fillStyle = ringCol;
                                            ctx.fill();
                                        }
                                    }

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 4

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: fp.phaseLabel(fp.phase).toUpperCase()
                                            color: fp.accentColor
                                            font.family: "Inter"
                                            font.pixelSize: 10
                                            font.bold: true
                                            font.letterSpacing: 2
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: fp.formatMMSS(fp.remainingSeconds)
                                            color: "#f4f1ea"
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 44
                                            font.bold: true
                                        }

                                        // Quick +/-5m tuning while paused
                                        Row {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            spacing: 12
                                            opacity: fp.running ? 0.25 : 1.0

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "−5m"
                                                color: minusMa.containsMouse ? "#f4f1ea" : "#7d7973"
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.pixelSize: 11
                                                MouseArea {
                                                    id: minusMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: fp.adjustMinutes(-5)
                                                }
                                            }

                                            // 4-session cycle dots
                                            Row {
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 5
                                                Repeater {
                                                    model: 4
                                                    delegate: Rectangle {
                                                        width: 6; height: 6; radius: 3
                                                        color: (index < (fp.completedSessions % 4)) || (fp.completedSessions > 0 && fp.completedSessions % 4 === 0)
                                                            ? fp.accentColor : "#26FFFFFF"
                                                    }
                                                }
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "+5m"
                                                color: plusMa.containsMouse ? "#f4f1ea" : "#7d7973"
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.pixelSize: 11
                                                MouseArea {
                                                    id: plusMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: fp.adjustMinutes(5)
                                                }
                                            }
                                        }
                                    }
                                }

                                // Active Pinned Task Banner
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 30
                                    radius: fp.innerRadius
                                    color: fp.pinnedTaskText !== "" ? "#16FFFFFF" : "#0AFFFFFF"
                                    border.width: 1
                                    border.color: fp.pinnedTaskText !== "" ? fp.borderColor : "#10FFFFFF"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 7

                                        Text {
                                            text: "◎"
                                            color: fp.pinnedTaskText !== "" ? fp.accentColor : "#5c5954"
                                            font.family: "Inter"
                                            font.pixelSize: 12
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: fp.pinnedTaskText !== "" ? fp.pinnedTaskText : "Pin a task to focus on"
                                            color: fp.pinnedTaskText !== "" ? "#f4f1ea" : "#6b6761"
                                            font.family: "Inter"
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                    }
                                }

                                // Controls Row: Reset · Start/Pause · Skip
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle {
                                        Layout.preferredWidth: 42
                                        Layout.preferredHeight: 38
                                        radius: fp.innerRadius
                                        color: rstMa.containsMouse ? "#1EFFFFFF" : "#10FFFFFF"
                                        border.width: 1; border.color: "#18FFFFFF"

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰜉"
                                            color: "#c8c4bc"
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 15
                                        }
                                        MouseArea {
                                            id: rstMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: fp.resetTimer()
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 38
                                        radius: fp.innerRadius
                                        color: fp.accentColor

                                        Text {
                                            anchors.centerIn: parent
                                            text: fp.running ? "Pause" : "Start"
                                            color: fp.fgOnAccent
                                            font.family: "Inter"
                                            font.pixelSize: 13
                                            font.bold: true
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: fp.toggleRun()
                                        }
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: 42
                                        Layout.preferredHeight: 38
                                        radius: fp.innerRadius
                                        color: skipMa.containsMouse ? "#1EFFFFFF" : "#10FFFFFF"
                                        border.width: 1; border.color: "#18FFFFFF"

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰒭"
                                            color: "#c8c4bc"
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 15
                                        }
                                        MouseArea {
                                            id: skipMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: fp.advancePhase(false)
                                        }
                                    }
                                }

                                // Auto-DND Toggle Row
                                RowLayout {
                                    Layout.fillWidth: true

                                    Text {
                                        text: "Auto-DND during focus"
                                        color: "#858078"
                                        font.family: "Inter"
                                        font.pixelSize: 11
                                    }

                                    Item { Layout.fillWidth: true }

                                    Rectangle {
                                        Layout.preferredWidth: 34
                                        Layout.preferredHeight: 18
                                        radius: 9
                                        color: fp.autoDnd ? fp.accentColor : "#22FFFFFF"
                                        Behavior on color { ColorAnimation { duration: 140 } }

                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            x: fp.autoDnd ? 18 : 2
                                            width: 14; height: 14; radius: 7
                                            color: fp.autoDnd ? fp.fgOnAccent : "#a6a29c"
                                            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: fp.autoDnd = !fp.autoDnd
                                        }
                                    }
                                }
                            }
                        }

                        // Vertical Divider
                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            color: fp.borderColor
                        }

                        // ── RIGHT PANE: PERSISTENT TASK MANAGER ──
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 22
                                spacing: 12

                                // Header + counts + Clear Done
                                RowLayout {
                                    Layout.fillWidth: true

                                    Text {
                                        text: "Tasks"
                                        color: "#f4f1ea"
                                        font.family: "Inter"
                                        font.pixelSize: 15
                                        font.bold: true
                                    }

                                    Text {
                                        text: fp.openCount() + " open"
                                        color: "#7d7973"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 11
                                    }

                                    Item { Layout.fillWidth: true }

                                    Rectangle {
                                        visible: fp.doneCount() > 0
                                        Layout.preferredWidth: clrTxt.implicitWidth + 14
                                        Layout.preferredHeight: 24
                                        radius: fp.innerRadius
                                        color: clrMa.containsMouse ? "#20FFFFFF" : "#10FFFFFF"

                                        Text {
                                            id: clrTxt
                                            anchors.centerIn: parent
                                            text: "Clear done"
                                            color: "#a6a29c"
                                            font.family: "Inter"
                                            font.pixelSize: 11
                                        }
                                        MouseArea {
                                            id: clrMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: fp.clearDoneTasks()
                                        }
                                    }
                                }

                                // Quick-Add Input Bar
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 38
                                    radius: fp.innerRadius
                                    color: "#12FFFFFF"
                                    border.width: 1
                                    border.color: taskInput.activeFocus ? fp.accentColor : "#1AFFFFFF"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 8
                                        spacing: 8

                                        Text {
                                            text: "+"
                                            color: fp.accentColor
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 15
                                            font.bold: true
                                        }

                                        TextInput {
                                            id: taskInput
                                            Layout.fillWidth: true
                                            color: "#f4f1ea"
                                            font.family: "Inter"
                                            font.pixelSize: 13
                                            clip: true
                                            selectByMouse: true

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: taskInput.text === ""
                                                text: "Add a task and press Enter..."
                                                color: "#6b6761"
                                                font.family: "Inter"
                                                font.pixelSize: 12
                                            }

                                            Keys.onEscapePressed: {
                                                if (taskInput.text !== "") {
                                                    taskInput.text = "";
                                                } else {
                                                    focusStage.forceActiveFocus();
                                                    fp.close();
                                                }
                                            }

                                            Keys.onReturnPressed: {
                                                if (taskInput.text.trim() !== "") {
                                                    fp.addTask(taskInput.text);
                                                    taskInput.text = "";
                                                }
                                            }
                                        }
                                    }
                                }

                                // Scrollable Task List
                                Flickable {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    contentWidth: width
                                    contentHeight: taskCol.implicitHeight
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds

                                    Column {
                                        id: taskCol
                                        width: parent.width
                                        spacing: 6

                                        Text {
                                            visible: fp.tasks.length === 0
                                            width: parent.width
                                            topPadding: 90
                                            horizontalAlignment: Text.AlignHCenter
                                            text: "No tasks yet"
                                            color: "#5f5c57"
                                            font.family: "Inter"
                                            font.pixelSize: 13
                                        }

                                        Repeater {
                                            model: fp.tasks

                                            delegate: Rectangle {
                                                id: tRow
                                                readonly property bool isPinned: fp.pinnedTaskId === modelData.id
                                                width: taskCol.width
                                                height: 38
                                                radius: fp.innerRadius
                                                color: isPinned ? "#1EFFFFFF" : (tRowMa.containsMouse ? "#14FFFFFF" : "#0AFFFFFF")
                                                border.width: 1
                                                border.color: isPinned ? fp.accentColor : "#10FFFFFF"

                                                MouseArea {
                                                    id: tRowMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                }

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 10
                                                    anchors.rightMargin: 8
                                                    spacing: 10

                                                    // Checkbox
                                                    Rectangle {
                                                        Layout.preferredWidth: 18
                                                        Layout.preferredHeight: 18
                                                        radius: 5
                                                        color: modelData.done ? fp.accentColor : "transparent"
                                                        border.width: 1
                                                        border.color: modelData.done ? fp.accentColor : (modelData.urgent ? "#ef4444" : "#44FFFFFF")

                                                        Text {
                                                            visible: modelData.done
                                                            anchors.centerIn: parent
                                                            text: "✓"
                                                            color: fp.fgOnAccent
                                                            font.family: "Inter"
                                                            font.pixelSize: 11
                                                            font.bold: true
                                                        }

                                                        MouseArea {
                                                            anchors.fill: parent
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: fp.toggleTaskDone(modelData.id)
                                                        }
                                                    }

                                                    // Task Label (click to toggle done, right-click to flag urgent)
                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.text
                                                        color: modelData.done ? "#6b6761" : "#f4f1ea"
                                                        font.family: "Inter"
                                                        font.pixelSize: 13
                                                        font.strikeout: modelData.done
                                                        elide: Text.ElideRight

                                                        MouseArea {
                                                            anchors.fill: parent
                                                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: function(ev) {
                                                                if (ev.button === Qt.RightButton) fp.toggleTaskUrgent(modelData.id);
                                                                else fp.toggleTaskDone(modelData.id);
                                                            }
                                                        }
                                                    }

                                                    // Urgent Dot (click to toggle)
                                                    Rectangle {
                                                        visible: !modelData.done
                                                        Layout.preferredWidth: 8
                                                        Layout.preferredHeight: 8
                                                        radius: 4
                                                        color: modelData.urgent ? "#ef4444" : (urgMa.containsMouse ? "#55FFFFFF" : "#18FFFFFF")

                                                        MouseArea {
                                                            id: urgMa
                                                            anchors.fill: parent
                                                            anchors.margins: -5
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: fp.toggleTaskUrgent(modelData.id)
                                                        }
                                                    }

                                                    // Pin to Pomodoro Focus button
                                                    Rectangle {
                                                        visible: !modelData.done
                                                        Layout.preferredWidth: 24
                                                        Layout.preferredHeight: 24
                                                        radius: 6
                                                        color: tRow.isPinned ? fp.accentColor : (pinMa.containsMouse ? "#1EFFFFFF" : "transparent")

                                                        Text {
                                                            anchors.centerIn: parent
                                                            text: "◎"
                                                            color: tRow.isPinned ? fp.fgOnAccent : "#8e8982"
                                                            font.family: "Inter"
                                                            font.pixelSize: 12
                                                        }

                                                        MouseArea {
                                                            id: pinMa
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                fp.pinnedTaskId = (fp.pinnedTaskId === modelData.id) ? "" : modelData.id;
                                                            }
                                                        }
                                                    }

                                                    // Delete button
                                                    Rectangle {
                                                        Layout.preferredWidth: 22
                                                        Layout.preferredHeight: 22
                                                        radius: 6
                                                        color: delMa.containsMouse ? "#2Edc2626" : "transparent"

                                                        Text {
                                                            anchors.centerIn: parent
                                                            text: "×"
                                                            color: delMa.containsMouse ? "#fca5a5" : "#6b6761"
                                                            font.family: "Inter"
                                                            font.pixelSize: 14
                                                        }

                                                        MouseArea {
                                                            id: delMa
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: fp.deleteTask(modelData.id)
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
}
