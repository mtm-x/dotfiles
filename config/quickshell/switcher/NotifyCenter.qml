import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Layouts

Item {
    id: nc

    property color accentColor: "#f4f1ea"
    property color fgOnAccent: "#09090b"
    property int panelRadius: 16
    property int topMargin: 52

    property bool drawerOpen: false
    property bool dnd: false
    property var history: []
    property var toasts: []
    property int clockTick: 0

    // Refresh calendar + relative timestamps every 30s while drawer is open
    Timer {
        interval: 30000
        running: nc.drawerOpen
        repeat: true
        onTriggered: nc.clockTick++
    }

    function resolveIcon(appIcon, desktopEntry, appName) {
        var candidates = [appIcon, desktopEntry, appName];
        for (var i = 0; i < candidates.length; i++) {
            var c = candidates[i];
            if (!c || c === "") continue;
            if (c.startsWith("/") || c.startsWith("file://"))
                return c.startsWith("file://") ? c : ("file://" + c);
            var direct = Quickshell.iconPath(c, true);
            if (direct && direct !== "") return direct;
            var entry = DesktopEntries.heuristicLookup(c);
            if (entry && entry.icon) {
                var looked = Quickshell.iconPath(entry.icon, true);
                if (looked && looked !== "") return looked;
            }
        }
        return "";
    }

    function formatAge(ms, _tick) {
        var diff = Math.max(0, Math.floor((Date.now() - ms) / 1000));
        if (diff < 60) return "now";
        if (diff < 3600) return Math.floor(diff / 60) + "m";
        if (diff < 86400) return Math.floor(diff / 3600) + "h";
        return Math.floor(diff / 86400) + "d";
    }

    function syncWaybar() {
        var count = nc.history.length;
        var text = "󰂚";
        var cls = "none";
        if (nc.dnd) {
            text = "󰂛";
            cls = "dnd";
        } else if (count > 0) {
            text = "󱅫 " + count;
            cls = "unread";
        }
        var payload = JSON.stringify({ text: text, class: cls });
        waybarSyncProc.command = [
            "sh", "-c",
            "mkdir -p \"$HOME/.cache\" && printf '%s\\n' \"$1\" > \"$HOME/.cache/monolith-notify.json\" && pkill -RTMIN+8 -x waybar 2>/dev/null || true",
            "sh", payload
        ];
        waybarSyncProc.running = true;
    }

    Process {
        id: waybarSyncProc
        running: false
    }

    Component.onCompleted: syncWaybar()

    function toggleDrawer() {
        nc.clockTick++;
        nc.drawerOpen = !nc.drawerOpen;
    }

    function toggleDnd() {
        nc.dnd = !nc.dnd;
        if (nc.dnd) nc.toasts = [];
        nc.syncWaybar();
    }

    function dismissToast(nid) {
        var next = [];
        for (var i = 0; i < nc.toasts.length; i++) {
            if (nc.toasts[i].id !== nid) next.push(nc.toasts[i]);
        }
        nc.toasts = next;
    }

    function dismissNotification(nid) {
        nc.dismissToast(nid);
        var next = [];
        for (var i = 0; i < nc.history.length; i++) {
            var item = nc.history[i];
            if (item.id === nid) {
                try { if (item.ref) item.ref.dismiss(); } catch (e) {}
            } else {
                next.push(item);
            }
        }
        nc.history = next;
        nc.syncWaybar();
    }

    function clearAll() {
        for (var i = 0; i < nc.history.length; i++) {
            try { if (nc.history[i].ref) nc.history[i].ref.dismiss(); } catch (e) {}
        }
        nc.history = [];
        nc.toasts = [];
        nc.syncWaybar();
    }

    // Active MPRIS player helper
    function activePlayer() {
        var list = Mpris.players.values;
        if (!list || list.length === 0) return null;
        for (var i = 0; i < list.length; i++) {
            if (list[i] && list[i].isPlaying) return list[i];
        }
        return list[0];
    }

    // Build 42-cell calendar model for current month (Mon-Sun)
    function buildCalendar(_tick) {
        var now = new Date();
        var year = now.getFullYear();
        var month = now.getMonth();
        var today = now.getDate();
        var firstDay = (new Date(year, month, 1).getDay() + 6) % 7; // Monday = 0
        var daysInMonth = new Date(year, month + 1, 0).getDate();
        var daysInPrev = new Date(year, month, 0).getDate();
        var cells = [];
        for (var i = 0; i < 42; i++) {
            var dayNum = i - firstDay + 1;
            if (dayNum <= 0) {
                cells.push({ day: daysInPrev + dayNum, current: false, today: false });
            } else if (dayNum > daysInMonth) {
                cells.push({ day: dayNum - daysInMonth, current: false, today: false });
            } else {
                cells.push({ day: dayNum, current: true, today: dayNum === today });
            }
        }
        // Drop trailing week if entirely next month
        if (!cells[35].current) cells = cells.slice(0, 35);
        return cells;
    }

    function dateInfo(_tick) {
        var now = new Date();
        var days = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
        var months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
        var d = now.getDate();
        return {
            dayNum: (d < 10 ? "0" : "") + d,
            weekday: days[now.getDay()],
            monthYear: months[now.getMonth()] + " " + now.getFullYear()
        };
    }

    NotificationServer {
        id: server
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: false
        actionsSupported: true
        imageSupported: true
        inlineReplySupported: false

        onNotification: function(n) {
            n.tracked = true;
            var nid = n.id;
            var img = (n.image && n.image !== "") ? n.image : "";
            var iconUrl = nc.resolveIcon(n.appIcon, n.desktopEntry, n.appName);
            var isCrit = (n.urgency === NotificationUrgency.Critical);
            var timeoutMs = isCrit ? 0 : ((n.expireTimeout && n.expireTimeout > 0) ? Math.min(10000, Math.max(2500, Math.round(n.expireTimeout * 1000))) : 4500);

            var entry = {
                id: nid,
                ref: n,
                appName: n.appName || "System",
                iconUrl: iconUrl,
                image: img,
                summary: n.summary || "",
                body: n.body || "",
                critical: isCrit,
                actions: n.actions || [],
                timeMs: Date.now(),
                durationMs: timeoutMs
            };

            // Replace if same ID exists, otherwise prepend
            var nextHist = [entry];
            for (var i = 0; i < nc.history.length && nextHist.length < 50; i++) {
                if (nc.history[i].id !== nid) nextHist.push(nc.history[i]);
            }
            nc.history = nextHist;

            if (!nc.dnd || isCrit) {
                var nextToasts = [entry];
                for (var j = 0; j < nc.toasts.length && nextToasts.length < 4; j++) {
                    if (nc.toasts[j].id !== nid) nextToasts.push(nc.toasts[j]);
                }
                nc.toasts = nextToasts;
            }

            n.closed.connect(function() {
                nc.dismissToast(nid);
                var cleaned = [];
                for (var k = 0; k < nc.history.length; k++) {
                    if (nc.history[k].id !== nid) cleaned.push(nc.history[k]);
                }
                nc.history = cleaned;
                nc.syncWaybar();
            });

            nc.syncWaybar();
        }
    }

    // =====================================================================
    // LIVE FLOATING TOAST POPUPS (TOP-RIGHT)
    // =====================================================================
    LazyLoader {
        active: nc.toasts.length > 0 && !nc.drawerOpen

        PanelWindow {
            id: toastWin

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-notify-toast"
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            anchors {
                top: true
                right: true
            }
            margins {
                top: nc.topMargin
                right: 12
            }

            implicitWidth: 360
            implicitHeight: Math.min(480, toastCol.implicitHeight + 8)

            ColumnLayout {
                id: toastCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: 8

                Repeater {
                    model: nc.toasts

                    delegate: Rectangle {
                        id: toastCard
                        Layout.fillWidth: true
                        implicitHeight: toastInner.implicitHeight + 24

                        readonly property int notifId: modelData.id
                        property bool hovered: false
                        property real remaining: 1.0

                        radius: nc.panelRadius - 2
                        color: "#EB0A0A0D"
                        border.width: 1
                        border.color: modelData.critical ? "#88dc2626" : "#1EFFFFFF"
                        opacity: 0
                        x: 24

                        Component.onCompleted: {
                            opacity = 1;
                            x = 0;
                        }

                        Behavior on opacity {
                            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                        }
                        Behavior on x {
                            NumberAnimation { duration: 220; easing.type: Easing.OutExpo }
                        }

                        Timer {
                            interval: 40
                            repeat: true
                            running: modelData.durationMs > 0 && !toastCard.hovered
                            onTriggered: {
                                toastCard.remaining -= (40.0 / modelData.durationMs);
                                if (toastCard.remaining <= 0) {
                                    stop();
                                    nc.dismissToast(modelData.id);
                                }
                            }
                        }

                        // Critical left accent hairline
                        Rectangle {
                            visible: modelData.critical
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.topMargin: 10
                            anchors.bottomMargin: 10
                            width: 2
                            radius: 1
                            color: "#dc2626"
                        }

                        // Bottom countdown progress hairline
                        Rectangle {
                            visible: modelData.durationMs > 0
                            anchors.left: parent.left
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            height: 2
                            radius: 1
                            width: Math.max(0, Math.round((parent.width - 28) * toastCard.remaining))
                            color: modelData.critical ? "#dc2626" : nc.accentColor
                        }

                        ColumnLayout {
                            id: toastInner
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                // App icon or notification image
                                ClippingRectangle {
                                    visible: modelData.image !== "" || modelData.iconUrl !== ""
                                    Layout.preferredWidth: 34
                                    Layout.preferredHeight: 34
                                    Layout.alignment: Qt.AlignTop
                                    radius: 9
                                    color: "#18181D"

                                    Image {
                                        anchors.fill: parent
                                        visible: modelData.image !== ""
                                        source: modelData.image
                                        fillMode: Image.PreserveAspectCrop
                                        mipmap: true
                                    }

                                    IconImage {
                                        anchors.centerIn: parent
                                        visible: modelData.image === "" && modelData.iconUrl !== ""
                                        source: modelData.iconUrl
                                        implicitSize: 22
                                        mipmap: true
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Text {
                                            text: modelData.appName
                                            color: "#7a7670"
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 10
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }

                                        Item { Layout.fillWidth: true }

                                        Text {
                                            text: "×"
                                            color: closeHover.containsMouse ? "#f4f1ea" : "#68655f"
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 13

                                            MouseArea {
                                                id: closeHover
                                                anchors.fill: parent
                                                anchors.margins: -6
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: nc.dismissToast(modelData.id)
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        visible: modelData.summary !== ""
                                        text: modelData.summary
                                        color: "#f4f1ea"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 12
                                        font.bold: true
                                        wrapMode: Text.Wrap
                                        maximumLineCount: 2
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        visible: modelData.body !== ""
                                        text: modelData.body
                                        color: "#b0aca4"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 11
                                        wrapMode: Text.Wrap
                                        maximumLineCount: 3
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            // Action pills
                            RowLayout {
                                Layout.fillWidth: true
                                visible: modelData.actions && modelData.actions.length > 0
                                spacing: 6

                                Repeater {
                                    model: modelData.actions
                                    delegate: Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 26
                                        radius: 8
                                        color: actArea.containsMouse ? "#f4f1ea" : "#14FFFFFF"

                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.text || ""
                                            color: actArea.containsMouse ? "#09090b" : "#d4d0c8"
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 11
                                            font.bold: actArea.containsMouse
                                            elide: Text.ElideRight
                                        }

                                        MouseArea {
                                            id: actArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                try { modelData.invoke(); } catch (e) {}
                                                nc.dismissToast(toastCard.notifId);
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            z: -1
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onEntered: toastCard.hovered = true
                            onExited: toastCard.hovered = false
                            onClicked: function(ev) {
                                if (ev.button === Qt.RightButton) {
                                    nc.dismissToast(modelData.id);
                                } else {
                                    nc.dismissToast(modelData.id);
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =====================================================================
    // BESPOKE NOTIFICATION DRAWER (CALENDAR + MEDIA + TIMELINE)
    // =====================================================================
    LazyLoader {
        active: nc.drawerOpen

        PanelWindow {
            id: drawerWin

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-notify-drawer"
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
                id: drawerRoot
                anchors.fill: parent
                focus: true

                Keys.onEscapePressed: nc.drawerOpen = false

                // Invisible click-outside dismiss area
                MouseArea {
                    anchors.fill: parent
                    onClicked: nc.drawerOpen = false
                }

                // Right-docked sculpted smoked-glass panel
                Rectangle {
                    id: drawerPanel
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    anchors.topMargin: nc.topMargin
                    anchors.bottomMargin: 12
                    anchors.rightMargin: 12
                    width: 392
                    radius: nc.panelRadius
                    color: "#E809090C"
                    border.width: 1
                    border.color: "#1BFFFFFF"
                    opacity: 0
                    transform: Translate { id: panelSlide; x: 28 }

                    Component.onCompleted: {
                        opacity = 1;
                        panelSlide.x = 0;
                    }

                    Behavior on opacity {
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }

                    NumberAnimation {
                        target: panelSlide
                        property: "x"
                        from: 28
                        to: 0
                        duration: 220
                        easing.type: Easing.OutExpo
                        running: true
                    }

                    // Absorb clicks inside panel
                    MouseArea {
                        anchors.fill: parent
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 14

                        // ── 1. EDITORIAL DATE + SWISS CALENDAR ──
                        ColumnLayout {
                            id: calSection
                            Layout.fillWidth: true
                            spacing: 12

                            readonly property var info: nc.dateInfo(nc.clockTick)
                            readonly property var calCells: nc.buildCalendar(nc.clockTick)

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                Text {
                                    text: calSection.info.dayNum
                                    color: "#f4f1ea"
                                    font.family: "CaskaydiaCove Nerd Font"
                                    font.pixelSize: 36
                                    font.bold: true
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        text: calSection.info.weekday
                                        color: "#f4f1ea"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 13
                                        font.bold: true
                                    }

                                    Text {
                                        text: calSection.info.monthYear
                                        color: "#76726c"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 11
                                    }
                                }

                                // Silent (DND) pill toggle
                                Rectangle {
                                    Layout.preferredWidth: 34
                                    Layout.preferredHeight: 34
                                    radius: 17
                                    color: nc.dnd ? nc.accentColor : (dndHover.containsMouse ? "#1EFFFFFF" : "#10FFFFFF")

                                    Text {
                                        anchors.centerIn: parent
                                        text: nc.dnd ? "󰂛" : "󰂚"
                                        color: nc.dnd ? nc.fgOnAccent : "#c8c4bc"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 14
                                    }

                                    MouseArea {
                                        id: dndHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: nc.toggleDnd()
                                    }
                                }
                            }

                            // Weekday strip + Month Grid
                            GridLayout {
                                Layout.fillWidth: true
                                columns: 7
                                columnSpacing: 2
                                rowSpacing: 4

                                Repeater {
                                    model: ["M", "T", "W", "T", "F", "S", "S"]
                                    delegate: Text {
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        text: modelData
                                        color: "#5c5954"
                                        font.family: "CaskaydiaCove Nerd Font"
                                        font.pixelSize: 10
                                        font.bold: true
                                    }
                                }

                                Repeater {
                                    model: calSection.calCells
                                    delegate: Item {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 26

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 24
                                            height: 24
                                            radius: 12
                                            visible: modelData.today
                                            color: nc.accentColor
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.day
                                            color: modelData.today ? nc.fgOnAccent : (modelData.current ? "#b6b2aa" : "#3a3835")
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 11
                                            font.bold: modelData.today
                                        }
                                    }
                                }
                            }
                        }

                        // Hairline divider
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: "#14FFFFFF"
                        }

                        // ── 2. LIVE MEDIA CARD (AUTO-HIDDEN WHEN NO PLAYER) ──
                        Item {
                            id: mediaWrap
                            readonly property var player: nc.activePlayer()
                            visible: player !== null && (player.trackTitle || "") !== ""
                            Layout.fillWidth: true
                            Layout.preferredHeight: visible ? 72 : 0

                            Rectangle {
                                anchors.fill: parent
                                radius: 13
                                color: "#121216"
                                border.width: 1
                                border.color: "#16FFFFFF"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 9
                                    spacing: 11

                                    ClippingRectangle {
                                        Layout.preferredWidth: 52
                                        Layout.preferredHeight: 52
                                        radius: 9
                                        color: "#1B1B20"

                                        Image {
                                            anchors.fill: parent
                                            source: (mediaWrap.player && mediaWrap.player.trackArtUrl) ? mediaWrap.player.trackArtUrl : ""
                                            fillMode: Image.PreserveAspectCrop
                                            mipmap: true
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            visible: !mediaWrap.player || !mediaWrap.player.trackArtUrl || mediaWrap.player.trackArtUrl === ""
                                            text: "♪"
                                            color: "#68655f"
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 18
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            text: mediaWrap.player ? (mediaWrap.player.trackTitle || "") : ""
                                            color: "#f4f1ea"
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 12
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: mediaWrap.player ? (mediaWrap.player.trackArtist || mediaWrap.player.identity || "") : ""
                                            color: "#7c7872"
                                            font.family: "CaskaydiaCove Nerd Font"
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Row {
                                        spacing: 4

                                        Rectangle {
                                            width: 28; height: 28; radius: 14
                                            color: prevMa.containsMouse ? "#1EFFFFFF" : "transparent"
                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰒮"
                                                color: "#b6b2aa"
                                                font.family: "CaskaydiaCove Nerd Font"
                                                font.pixelSize: 13
                                            }
                                            MouseArea {
                                                id: prevMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: if (mediaWrap.player) mediaWrap.player.previous()
                                            }
                                        }

                                        Rectangle {
                                            width: 30; height: 30; radius: 15
                                            color: nc.accentColor
                                            Text {
                                                anchors.centerIn: parent
                                                text: (mediaWrap.player && mediaWrap.player.isPlaying) ? "󰏤" : "󰐊"
                                                color: nc.fgOnAccent
                                                font.family: "CaskaydiaCove Nerd Font"
                                                font.pixelSize: 13
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: if (mediaWrap.player) mediaWrap.player.togglePlaying()
                                            }
                                        }

                                        Rectangle {
                                            width: 28; height: 28; radius: 14
                                            color: nextMa.containsMouse ? "#1EFFFFFF" : "transparent"
                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰒭"
                                                color: "#b6b2aa"
                                                font.family: "CaskaydiaCove Nerd Font"
                                                font.pixelSize: 13
                                            }
                                            MouseArea {
                                                id: nextMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: if (mediaWrap.player) mediaWrap.player.next()
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ── 3. FEED HEADER ──
                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                text: nc.history.length > 0 ? ("つうち  " + nc.history.length) : "つうち"
                                color: "#9e9a93"
                                font.family: "Noto Sans CJK JP"
                                font.pixelSize: 12
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                visible: nc.history.length > 0
                                text: "Clear"
                                color: clearMa.containsMouse ? "#f4f1ea" : "#68655f"
                                font.family: "CaskaydiaCove Nerd Font"
                                font.pixelSize: 11

                                MouseArea {
                                    id: clearMa
                                    anchors.fill: parent
                                    anchors.margins: -6
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: nc.clearAll()
                                }
                            }
                        }

                        // ── 4. NOTIFICATION FEED ──
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            // Quiet empty mark
                            Text {
                                anchors.centerIn: parent
                                visible: nc.history.length === 0
                                text: nc.dnd ? "󰂛" : "󰂚"
                                color: "#28FFFFFF"
                                font.family: "CaskaydiaCove Nerd Font"
                                font.pixelSize: 32
                            }

                            ListView {
                                id: feedList
                                anchors.fill: parent
                                visible: nc.history.length > 0
                                model: nc.history
                                spacing: 8
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds

                                delegate: Rectangle {
                                    id: card
                                    width: feedList.width
                                    implicitHeight: cardInner.implicitHeight + 22
                                    radius: 12
                                    color: cardHover.containsMouse ? "#19191F" : "#121216"
                                    border.width: 1
                                    border.color: modelData.critical ? "#66dc2626" : "#14FFFFFF"

                                    Behavior on color {
                                        ColorAnimation { duration: 120 }
                                    }

                                    Rectangle {
                                        visible: modelData.critical
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        anchors.topMargin: 10
                                        anchors.bottomMargin: 10
                                        width: 2
                                        radius: 1
                                        color: "#dc2626"
                                    }

                                    MouseArea {
                                        id: cardHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.RightButton
                                        onClicked: nc.dismissNotification(modelData.id)
                                    }

                                    ColumnLayout {
                                        id: cardInner
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.margins: 11
                                        spacing: 6

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 10

                                            ClippingRectangle {
                                                visible: modelData.image !== "" || modelData.iconUrl !== ""
                                                Layout.preferredWidth: 34
                                                Layout.preferredHeight: 34
                                                Layout.alignment: Qt.AlignTop
                                                radius: 9
                                                color: "#1B1B21"

                                                Image {
                                                    anchors.fill: parent
                                                    visible: modelData.image !== ""
                                                    source: modelData.image
                                                    fillMode: Image.PreserveAspectCrop
                                                    mipmap: true
                                                }

                                                IconImage {
                                                    anchors.centerIn: parent
                                                    visible: modelData.image === "" && modelData.iconUrl !== ""
                                                    source: modelData.iconUrl
                                                    implicitSize: 21
                                                    mipmap: true
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 6

                                                    Text {
                                                        text: modelData.appName
                                                        color: "#76726c"
                                                        font.family: "CaskaydiaCove Nerd Font"
                                                        font.pixelSize: 10
                                                        font.bold: true
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        text: nc.formatAge(modelData.timeMs, nc.clockTick)
                                                        color: "#55524d"
                                                        font.family: "CaskaydiaCove Nerd Font"
                                                        font.pixelSize: 10
                                                    }

                                                    Item { Layout.fillWidth: true }

                                                    Text {
                                                        text: "×"
                                                        opacity: cardHover.containsMouse || itemClose.containsMouse ? 1.0 : 0.35
                                                        color: itemClose.containsMouse ? "#f4f1ea" : "#76726c"
                                                        font.family: "CaskaydiaCove Nerd Font"
                                                        font.pixelSize: 13

                                                        MouseArea {
                                                            id: itemClose
                                                            anchors.fill: parent
                                                            anchors.margins: -6
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: nc.dismissNotification(modelData.id)
                                                        }
                                                    }
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    visible: modelData.summary !== ""
                                                    text: modelData.summary
                                                    color: "#f4f1ea"
                                                    font.family: "CaskaydiaCove Nerd Font"
                                                    font.pixelSize: 12
                                                    font.bold: true
                                                    wrapMode: Text.Wrap
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    visible: modelData.body !== ""
                                                    text: modelData.body
                                                    color: "#aaa69e"
                                                    font.family: "CaskaydiaCove Nerd Font"
                                                    font.pixelSize: 11
                                                    wrapMode: Text.Wrap
                                                    maximumLineCount: 4
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            visible: modelData.actions && modelData.actions.length > 0
                                            spacing: 6

                                            Repeater {
                                                model: modelData.actions
                                                delegate: Rectangle {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 26
                                                    radius: 8
                                                    color: dActMa.containsMouse ? "#f4f1ea" : "#12FFFFFF"

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: modelData.text || ""
                                                        color: dActMa.containsMouse ? "#09090b" : "#c8c4bc"
                                                        font.family: "CaskaydiaCove Nerd Font"
                                                        font.pixelSize: 11
                                                        font.bold: dActMa.containsMouse
                                                        elide: Text.ElideRight
                                                    }

                                                    MouseArea {
                                                        id: dActMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            try { modelData.invoke(); } catch (e) {}
                                                            nc.drawerOpen = false;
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
