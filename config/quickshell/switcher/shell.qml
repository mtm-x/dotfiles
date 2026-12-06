import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

ShellRoot {
    id: root

    property bool open: false
    property int currentIndex: 0
    property var items: []

    // Active theme palette (synced via IPC or startup check — 0 extra RAM)
    property string activeThemeId: "sumi-ink"
    property color themeAccent: "#dc2626"
    property color themeAccentAlt: "#991b1b"
    property color themeAccentAura: "#38dc2626"
    property color themeAccentPill: "#E6dc2626"
    property color themeFgOnAccent: "#070709"
    property color themeBg: "#DE07070A"
    property color themeCardBg: "#FF111116"
    property color themeCardIdleBg: "#CC0B0B0F"
    property color themeBorder: "#1EFFFFFF"
    property int themeOsdTop: 44
    property int themeRadius: 10

    // Visual Theme Picker Deck state (LazyLoaded = 0 KB RAM when closed)
    property bool pickerOpen: false
    property int pickerIndex: 0
    readonly property var themeCatalog: [
        {
            id: "sumi-ink",
            num: "01",
            name: "Sumi-Ink",
            jp: "墨",
            style: "flat",
            barBg: "#000000",
            winBg: "#121216",
            winRadius: 2,
            accent: "#dc2626",
            fg: "#ece7df",
            swatches: ["#000000", "#16161c", "#ece7df", "#dc2626"]
        },
        {
            id: "monolith",
            num: "02",
            name: "Monolith",
            jp: "零",
            style: "floating",
            barBg: "#141418",
            winBg: "#141418",
            winRadius: 7,
            accent: "#f4f1ea",
            fg: "#f4f1ea",
            swatches: ["#09090b", "#18181c", "#f4f1ea", "#dc2626"]
        },
        {
            id: "kintsugi",
            num: "03",
            name: "Kintsugi",
            jp: "金",
            style: "kintsugi",
            barBg: "#0b0a08",
            winBg: "#14120e",
            winRadius: 7,
            accent: "#d4b16a",
            fg: "#f3ece0",
            swatches: ["#0b0a08", "#181510", "#f3ece0", "#d4b16a"]
        },
        {
            id: "nordic",
            num: "04",
            name: "Nordic",
            jp: "霜",
            style: "nordic",
            barBg: "#0f131a",
            winBg: "#171e29",
            winRadius: 6,
            accent: "#7aa2c4",
            fg: "#e5ecf4",
            swatches: ["#0f131a", "#1c2432", "#e5ecf4", "#7aa2c4"]
        },
        {
            id: "matcha",
            num: "05",
            name: "Matcha",
            jp: "茶",
            style: "matcha",
            barBg: "#111613",
            winBg: "#19211c",
            winRadius: 7,
            accent: "#8fb596",
            fg: "#e6e2d3",
            swatches: ["#111613", "#1d2621", "#e6e2d3", "#8fb596"]
        }
    ]

    // Subtle smoked-glass crossfade veil (LazyLoaded = 0 KB RAM when idle)
    property bool transitionActive: false
    property bool transitionClosing: false
    property string transitionMark: ""

    function applyThemePreset(id) {
        if (id === "nordic") {
            root.activeThemeId = "nordic";
            root.themeAccent = "#7aa2c4";
            root.themeAccentAlt = "#44627e";
            root.themeAccentAura = "#307aa2c4";
            root.themeAccentPill = "#EB7aa2c4";
            root.themeFgOnAccent = "#0f131a";
            root.themeBg = "#E60F131A";
            root.themeCardBg = "#FF161C26";
            root.themeCardIdleBg = "#CC121720";
            root.themeBorder = "#28A8C7E0";
            root.themeOsdTop = 46;
            root.themeRadius = 12;
        } else if (id === "matcha") {
            root.activeThemeId = "matcha";
            root.themeAccent = "#8fb596";
            root.themeAccentAlt = "#4c6954";
            root.themeAccentAura = "#308fb596";
            root.themeAccentPill = "#EB8fb596";
            root.themeFgOnAccent = "#111613";
            root.themeBg = "#E6111613";
            root.themeCardBg = "#FF18201B";
            root.themeCardIdleBg = "#CC131915";
            root.themeBorder = "#288FB596";
            root.themeOsdTop = 18;
            root.themeRadius = 14;
        } else if (id === "kintsugi") {
            root.activeThemeId = "kintsugi";
            root.themeAccent = "#d4b16a";
            root.themeAccentAlt = "#8a6a32";
            root.themeAccentAura = "#38d4b16a";
            root.themeAccentPill = "#EBd4b16a";
            root.themeFgOnAccent = "#0b0a08";
            root.themeBg = "#E60B0A08";
            root.themeCardBg = "#FF15130F";
            root.themeCardIdleBg = "#CC0E0C09";
            root.themeBorder = "#2Ed4b16a";
            root.themeOsdTop = 54;
            root.themeRadius = 14;
        } else if (id === "monolith") {
            root.activeThemeId = "monolith";
            root.themeAccent = "#f4f1ea";
            root.themeAccentAlt = "#a8a49c";
            root.themeAccentAura = "#28f4f1ea";
            root.themeAccentPill = "#F0f4f1ea";
            root.themeFgOnAccent = "#09090b";
            root.themeBg = "#E00A0A0C";
            root.themeCardBg = "#FF151519";
            root.themeCardIdleBg = "#CC0E0E11";
            root.themeBorder = "#1FFFFFFF";
            root.themeOsdTop = 52;
            root.themeRadius = 14;
        } else {
            root.activeThemeId = "sumi-ink";
            root.themeAccent = "#dc2626";
            root.themeAccentAlt = "#991b1b";
            root.themeAccentAura = "#38dc2626";
            root.themeAccentPill = "#E6dc2626";
            root.themeFgOnAccent = "#070709";
            root.themeBg = "#DE07070A";
            root.themeCardBg = "#FF111116";
            root.themeCardIdleBg = "#CC0B0B0F";
            root.themeBorder = "#1EFFFFFF";
            root.themeOsdTop = 44;
            root.themeRadius = 10;
        }
    }

    function openThemePicker() {
        if (root.pickerOpen) {
            root.pickerOpen = false;
            return;
        }
        var idx = 0;
        for (var i = 0; i < root.themeCatalog.length; i++) {
            if (root.themeCatalog[i].id === root.activeThemeId) {
                idx = i;
                break;
            }
        }
        root.pickerIndex = idx;
        root.pickerOpen = true;
    }

    function selectThemeFromPicker(idx) {
        if (idx < 0 || idx >= root.themeCatalog.length)
            return;
        var chosen = root.themeCatalog[idx];
        root.pickerOpen = false;
        switchThemeProc.command = [
            "sh", "-c",
            "\"$HOME/.config/personal_scripts/theme-switch.sh\" " + chosen.id
        ];
        switchThemeProc.running = true;
    }

    Process {
        id: switchThemeProc
        running: false
    }

    Timer {
        id: transitionHoldTimer
        interval: 420
        repeat: false
        onTriggered: {
            root.transitionClosing = true;
            transitionUnloadTimer.restart();
        }
    }

    Timer {
        id: transitionUnloadTimer
        interval: 260
        repeat: false
        onTriggered: {
            root.transitionActive = false;
            root.transitionClosing = false;
        }
    }

    function playThemeTransition(id, mark) {
        applyThemePreset(id);
        var defaultMark = "墨";
        if (id === "monolith") defaultMark = "零";
        else if (id === "kintsugi") defaultMark = "金";
        else if (id === "nordic") defaultMark = "霜";
        else if (id === "matcha") defaultMark = "茶";
        root.transitionMark = mark || defaultMark;
        root.transitionClosing = false;
        root.transitionActive = true;
        transitionUnloadTimer.stop();
        transitionHoldTimer.restart();
    }

    Process {
        id: initThemeProc
        running: true
        command: ["sh", "-c", "cat \"$HOME/.config/hypr-themes/current\" 2>/dev/null || echo sumi-ink"]
        stdout: SplitParser {
            onRead: function(line) {
                var id = line.trim();
                if (id !== "")
                    root.applyThemePreset(id);
            }
        }
    }

    // OSD state (volume / mic / brightness — shares this process at 0 extra RAM)
    property bool osdOpen: false
    property string osdKind: "volume"
    property int osdValue: 0
    property bool osdMuted: false
    property string osdLabel: ""

    Timer {
        id: osdHideTimer
        interval: 1350
        repeat: false
        onTriggered: root.osdOpen = false
    }

    function showOsd(kind, value, muted, label) {
        root.osdKind = kind;
        root.osdValue = Math.max(0, Math.min(100, value));
        root.osdMuted = muted;
        root.osdLabel = label || "";
        root.osdOpen = true;
        osdHideTimer.restart();
    }

    function resolveIcon(appClass) {
        if (!appClass) return "";
        var entry = DesktopEntries.heuristicLookup(appClass);
        if (entry && entry.icon)
            return Quickshell.iconPath(entry.icon, true);
        return Quickshell.iconPath(appClass.toLowerCase(), true);
    }

    function collectWindows() {
        Hyprland.refreshToplevels();
        var list = [];
        var toplevels = Hyprland.toplevels.values;
        for (var i = 0; i < toplevels.length; i++) {
            var t = toplevels[i];
            if (!t || !t.workspace || t.workspace.id <= 0)
                continue;
            var ipc = t.lastIpcObject || {};
            var appClass = ipc.class || ipc.initialClass || "";
            list.push({
                address: t.address,
                title: t.title || appClass || "Window",
                appClass: appClass,
                iconUrl: resolveIcon(appClass),
                wsId: t.workspace.id,
                wsName: t.workspace.name || String(t.workspace.id),
                focusHistoryID: (ipc.focusHistoryID !== undefined) ? ipc.focusHistoryID : 999,
                wayland: t.wayland
            });
        }
        // Most-Recently-Used order: index 0 is current window, index 1 is previous window
        list.sort(function(a, b) {
            if (a.focusHistoryID !== b.focusHistoryID)
                return a.focusHistoryID - b.focusHistoryID;
            return a.wsId - b.wsId;
        });
        return list;
    }

    function step(delta) {
        if (!root.open) {
            var list = collectWindows();
            if (list.length === 0) {
                resetSubmapProc.running = true;
                return;
            }
            root.items = list;
            root.currentIndex = (list.length > 1) ? ((delta > 0) ? 1 : list.length - 1) : 0;
            root.open = true;
        } else {
            var n = root.items.length;
            if (n === 0) {
                cancel();
                return;
            }
            root.currentIndex = (root.currentIndex + delta + n) % n;
        }
    }

    function commit() {
        if (!root.open) {
            resetSubmapProc.running = true;
            return;
        }
        var idx = root.currentIndex;
        var target = (idx >= 0 && idx < root.items.length) ? root.items[idx] : null;
        root.open = false;
        root.items = [];
        if (target && target.address) {
            var addr = target.address;
            if (!addr.startsWith("0x"))
                addr = "0x" + addr;
            focusProc.command = [
                "hyprctl", "eval",
                "hl.dispatch(hl.dsp.submap('reset')); hl.dispatch(hl.dsp.focus({ window = 'address:" + addr + "' }))"
            ];
            focusProc.running = true;
        } else {
            resetSubmapProc.running = true;
        }
    }

    function cancel() {
        root.open = false;
        root.items = [];
        resetSubmapProc.running = true;
    }

    Process {
        id: focusProc
        running: false
    }

    Process {
        id: resetSubmapProc
        running: false
        command: ["hyprctl", "eval", "hl.dispatch(hl.dsp.submap('reset'))"]
    }

    IpcHandler {
        target: "switcher"

        function next(): void   { root.step(1); }
        function prev(): void   { root.step(-1); }
        function commit(): void { root.commit(); }
        function cancel(): void { root.cancel(); }
    }

    IpcHandler {
        target: "osd"

        function display(kind: string, value: int, muted: bool, label: string): void {
            root.showOsd(kind, value, muted, label);
        }
    }

    IpcHandler {
        target: "theme"

        function apply(id: string): void {
            root.applyThemePreset(id);
        }

        function picker(): void {
            root.openThemePicker();
        }

        function morph(id: string, mark: string): void {
            root.playThemeTransition(id, mark);
        }

        function toggleBar(): void {
            if (nordicBarLoader.item) nordicBarLoader.item.toggleBar();
            else if (matchaBarLoader.item) matchaBarLoader.item.toggleBar();
            else if (topBarLoader.item) topBarLoader.item.toggleBar();
        }
    }

    // Legacy TopBar (Sumi-Ink · Monolith · Kintsugi — LazyLoaded only when active)
    LazyLoader {
        id: topBarLoader
        active: root.activeThemeId === "sumi-ink" || root.activeThemeId === "monolith" || root.activeThemeId === "kintsugi"

        TopBar {
            themeId: root.activeThemeId
            unreadCount: notifyCenter.history.length
            dndActive: notifyCenter.dnd
            onToggleNotifications: notifyCenter.toggleDrawer()
            onToggleDnd: notifyCenter.toggleDnd()
            onToggleAudio: audioPanel.toggle()
            onToggleWifi: wifiPanel.toggle()
            onToggleClock: clockOverlay.toggle()
            onToggleMusic: {
                switchThemeProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/music-scratchpad.sh\""];
                switchThemeProc.running = true;
            }
            onOpenThemePicker: root.openThemePicker()
            onToggleTheme: {
                switchThemeProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/theme-switch.sh\" --toggle"];
                switchThemeProc.running = true;
            }
        }
    }

    // Theme 4: Nordic Frost Top Bar (LazyLoaded — 0 KB when inactive)
    LazyLoader {
        id: nordicBarLoader
        active: root.activeThemeId === "nordic"

        NordicBar {
            unreadCount: notifyCenter.history.length
            dndActive: notifyCenter.dnd
            onToggleNotifications: notifyCenter.toggleDrawer()
            onToggleDnd: notifyCenter.toggleDnd()
            onToggleAudio: audioPanel.toggle()
            onToggleWifi: wifiPanel.toggle()
            onToggleClock: clockOverlay.toggle()
            onToggleMusic: {
                switchThemeProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/music-scratchpad.sh\""];
                switchThemeProc.running = true;
            }
            onOpenThemePicker: root.openThemePicker()
            onToggleTheme: {
                switchThemeProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/theme-switch.sh\" --toggle"];
                switchThemeProc.running = true;
            }
        }
    }

    // Theme 5: Matcha Slate Bottom Dock Bar (LazyLoaded — 0 KB when inactive)
    LazyLoader {
        id: matchaBarLoader
        active: root.activeThemeId === "matcha"

        MatchaBar {
            unreadCount: notifyCenter.history.length
            dndActive: notifyCenter.dnd
            onToggleNotifications: notifyCenter.toggleDrawer()
            onToggleDnd: notifyCenter.toggleDnd()
            onToggleAudio: audioPanel.toggle()
            onToggleWifi: wifiPanel.toggle()
            onToggleClock: clockOverlay.toggle()
            onToggleMusic: {
                switchThemeProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/music-scratchpad.sh\""];
                switchThemeProc.running = true;
            }
            onOpenThemePicker: root.openThemePicker()
            onToggleTheme: {
                switchThemeProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/theme-switch.sh\" --toggle"];
                switchThemeProc.running = true;
            }
        }
    }

    IpcHandler {
        target: "audio"

        function toggle(): void {
            audioPanel.toggle();
        }

        function close(): void {
            audioPanel.close();
        }
    }

    // Native PipeWire Audio Popup (replaces pavucontrol — zero mic capture streams)
    AudioPanel {
        id: audioPanel
        accentColor: root.themeAccent
        accentAlt: root.themeAccentAlt
        accentAura: root.themeAccentAura
        fgOnAccent: root.themeFgOnAccent
        panelBg: root.themeBg
        cardBg: root.themeCardBg
        cardIdleBg: root.themeCardIdleBg
        borderColor: root.themeBorder
        panelRadius: root.themeRadius + 2
        topMargin: root.themeOsdTop
    }

    IpcHandler {
        target: "notify"

        function toggle(): void {
            notifyCenter.toggleDrawer();
        }

        function dnd(): void {
            notifyCenter.toggleDnd();
        }

        function clear(): void {
            notifyCenter.clearAll();
        }
    }

    IpcHandler {
        target: "wallpaper"

        function toggle(): void {
            wallpaperPicker.toggle();
        }

        function random(): void {
            wallpaperPicker.toggle();
        }
    }

    IpcHandler {
        target: "power"

        function toggle(): void {
            powerMenu.toggle();
        }

        function picker(): void {
            powerMenu.openPicker();
        }

        function close(): void {
            powerMenu.close();
        }
    }

    IpcHandler {
        target: "bluetooth"

        function toggle(): void {
            bluetoothPanel.toggle();
        }

        function close(): void {
            bluetoothPanel.close();
        }
    }

    IpcHandler {
        target: "wifi"

        function toggle(): void {
            wifiPanel.toggle();
        }

        function close(): void {
            wifiPanel.close();
        }
    }

    // Native NetworkManager Wi-Fi Popover (LazyLoaded = 0 KB idle RAM)
    WifiPanel {
        id: wifiPanel
        themeId: root.activeThemeId
        accentColor: root.themeAccent
        accentAlt: root.themeAccentAlt
        accentAura: root.themeAccentAura
        fgOnAccent: root.themeFgOnAccent
        borderColor: root.themeBorder
        panelRadius: root.themeRadius
        topMargin: root.themeOsdTop
    }

    // Native BlueZ Bluetooth Popover (LazyLoaded = 0 KB idle RAM)
    BluetoothPanel {
        id: bluetoothPanel
        themeId: root.activeThemeId
        accentColor: root.themeAccent
        accentAlt: root.themeAccentAlt
        accentAura: root.themeAccentAura
        fgOnAccent: root.themeFgOnAccent
        borderColor: root.themeBorder
        panelRadius: root.themeRadius
        topMargin: root.themeOsdTop
    }

    IpcHandler {
        target: "clipboard"

        function toggle(): void {
            clipboardPanel.toggle();
        }

        function close(): void {
            clipboardPanel.close();
        }
    }

    ClipboardPanel {
        id: clipboardPanel
        themeId: root.activeThemeId
        borderColor: root.themeBorder
    }

    IpcHandler {
        target: "clock"

        function toggle(): void {
            clockOverlay.toggle();
        }

        function close(): void {
            clockOverlay.close();
        }
    }

    ClockOverlay {
        id: clockOverlay
        themeId: root.activeThemeId
        borderColor: root.themeBorder
    }

    // Bespoke Power Console (replaces wlogout; LazyLoaded = 0 KB idle RAM)
    PowerMenu {
        id: powerMenu
        themeId: root.activeThemeId
        accentColor: root.themeAccent
        accentAlt: root.themeAccentAlt
        accentAura: root.themeAccentAura
        fgOnAccent: root.themeFgOnAccent
        bgColor: root.themeBg
        cardBg: root.themeCardBg
        borderColor: root.themeBorder
        panelRadius: root.themeRadius
    }

    // Coverflow Wallpaper Picker (LazyLoaded inside WallpaperPicker = 0 KB RAM when closed)
    WallpaperPicker {
        id: wallpaperPicker
        accentColor: root.themeAccent
        accentAlt: root.themeAccentAlt
        accentAura: root.themeAccentAura
        fgOnAccent: root.themeFgOnAccent
        bgColor: root.themeBg
        borderColor: root.themeBorder
        panelRadius: root.themeRadius
    }

    // Unified Notification Center & Toasts across ALL themes
    NotifyCenter {
        id: notifyCenter
        accentColor: root.themeAccent
        fgOnAccent: root.themeFgOnAccent
        panelRadius: root.themeRadius + 2
        topMargin: root.themeOsdTop
    }

    LazyLoader {
        active: root.open

        PanelWindow {
            id: overlay

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-switcher"
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            readonly property int cardW: 340
            readonly property int cardH: 236
            readonly property int cardGap: 18
            readonly property int padX: 28
            readonly property int padY: 24
            readonly property int maxVisible: Math.min(root.items.length, 4)

            implicitWidth: Math.min(screen.width - 72, maxVisible * cardW + Math.max(0, maxVisible - 1) * cardGap + padX * 2)
            implicitHeight: cardH + padY * 2 + 26

            Item {
                id: rootAnim
                anchors.fill: parent
                opacity: 0
                scale: 0.94

                Component.onCompleted: {
                    opacity = 1;
                    scale = 1.0;
                }

                Behavior on opacity {
                    NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: 160; easing.type: Easing.OutExpo }
                }

                // Main smoky glass dock
                Rectangle {
                    id: deck
                    anchors.fill: parent
                    radius: root.themeRadius + 4
                    color: root.themeBg
                    border.width: 1
                    border.color: root.themeBorder

                    // Subtle theme-synced top light-bar crown
                    Rectangle {
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(parent.width * 0.42, 260)
                        height: 2
                        radius: 1
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 0.35; color: root.themeAccent }
                            GradientStop { position: 0.65; color: root.themeAccentAlt }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: overlay.padX
                        anchors.rightMargin: overlay.padX
                        anchors.topMargin: overlay.padY
                        anchors.bottomMargin: 16
                        spacing: 14

                        ListView {
                            id: carousel
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            orientation: ListView.Horizontal
                            spacing: overlay.cardGap
                            clip: true
                            interactive: false
                            model: root.items
                            currentIndex: root.currentIndex
                            highlightMoveDuration: 180
                            highlightMoveVelocity: -1
                            highlightRangeMode: root.items.length > 4 ? ListView.ApplyRange : ListView.NoHighlightRange
                            preferredHighlightBegin: (width - overlay.cardW) / 2
                            preferredHighlightEnd: (width + overlay.cardW) / 2

                            delegate: Item {
                                id: cardSlot
                                width: overlay.cardW
                                height: overlay.cardH

                                readonly property bool selected: index === root.currentIndex
                                z: selected ? 10 : 1

                                Item {
                                    id: cardScale
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    scale: cardSlot.selected ? 1.03 : 0.94
                                    opacity: cardSlot.selected ? 1.0 : 0.56

                                    Behavior on scale {
                                        NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
                                    }
                                    Behavior on opacity {
                                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                                    }

                                    // Soft theme-synced outer aura for the selected card
                                    Rectangle {
                                        anchors.fill: parent
                                        anchors.margins: -3
                                        radius: root.themeRadius + 3
                                        color: "transparent"
                                        border.width: cardSlot.selected ? 3 : 0
                                        border.color: root.themeAccentAura
                                        visible: cardSlot.selected
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: root.themeRadius
                                        color: cardSlot.selected ? root.themeCardBg : root.themeCardIdleBg
                                        border.width: cardSlot.selected ? 1.5 : 1
                                        border.color: cardSlot.selected ? root.themeAccent : root.themeBorder

                                        Behavior on border.color {
                                            ColorAnimation { duration: 140 }
                                        }

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            spacing: 8

                                            // Rounded live window preview
                                            ClippingRectangle {
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                radius: 7
                                                color: "#FF050507"

                                                ScreencopyView {
                                                    id: preview
                                                    anchors.centerIn: parent
                                                    live: true
                                                    captureSource: modelData.wayland
                                                    constraintSize: Qt.size(parent.width, parent.height)
                                                    width: {
                                                        if (sourceSize.width <= 0 || sourceSize.height <= 0)
                                                            return parent.width;
                                                        var r = Math.min(parent.width / sourceSize.width, parent.height / sourceSize.height);
                                                        return Math.round(sourceSize.width * r);
                                                    }
                                                    height: {
                                                        if (sourceSize.width <= 0 || sourceSize.height <= 0)
                                                            return parent.height;
                                                        var r = Math.min(parent.width / sourceSize.width, parent.height / sourceSize.height);
                                                        return Math.round(sourceSize.height * r);
                                                    }
                                                }

                                                // Subtle dark bottom vignette for readability
                                                Rectangle {
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.bottom: parent.bottom
                                                    height: 44
                                                    gradient: Gradient {
                                                        GradientStop { position: 0.0; color: "transparent" }
                                                        GradientStop { position: 1.0; color: "#CC050507" }
                                                    }
                                                }

                                                // Floating workspace pill (top-left)
                                                Rectangle {
                                                    anchors.top: parent.top
                                                    anchors.left: parent.left
                                                    anchors.margins: 8
                                                    radius: 5
                                                    color: cardSlot.selected ? root.themeAccentPill : "#B807070A"
                                                    border.width: cardSlot.selected ? 0 : 1
                                                    border.color: "#24FFFFFF"
                                                    implicitWidth: wsText.implicitWidth + 14
                                                    implicitHeight: 22

                                                    Text {
                                                        id: wsText
                                                        anchors.centerIn: parent
                                                        text: (modelData.wsId < 10 ? "0" : "") + modelData.wsName
                                                        color: cardSlot.selected ? root.themeFgOnAccent : "#d4cfc7"
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 10
                                                        font.bold: true
                                                    }
                                                }

                                                // Fallback center icon if frame not ready yet
                                                IconImage {
                                                    anchors.centerIn: parent
                                                    visible: !preview.hasContent && modelData.iconUrl !== ""
                                                    source: modelData.iconUrl
                                                    implicitSize: 42
                                                    mipmap: true
                                                }
                                            }

                                            // Bottom metadata bar: app icon + title + class
                                            RowLayout {
                                                Layout.fillWidth: true
                                                Layout.leftMargin: 4
                                                Layout.rightMargin: 4
                                                spacing: 9

                                                IconImage {
                                                    visible: modelData.iconUrl !== ""
                                                    source: modelData.iconUrl
                                                    implicitSize: 20
                                                    mipmap: true
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.title
                                                        color: cardSlot.selected ? "#f2ede6" : "#9c9690"
                                                        font.family: "Inter"
                                                        font.pixelSize: 12
                                                        font.bold: cardSlot.selected
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        visible: modelData.appClass !== ""
                                                        text: modelData.appClass
                                                        color: cardSlot.selected ? "#8a8580" : "#5a5652"
                                                        font.family: "Inter"
                                                        font.pixelSize: 10
                                                        elide: Text.ElideRight
                                                    }
                                                }
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.currentIndex = index;
                                                root.commit();
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Minimal indicator dots (no cluttered text footer)
                        Row {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 6

                            Repeater {
                                model: root.items.length
                                delegate: Rectangle {
                                    readonly property bool active: index === root.currentIndex
                                    width: active ? 22 : 6
                                    height: 5
                                    radius: 3
                                    color: active ? root.themeAccent : "#30FFFFFF"

                                    Behavior on width {
                                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                                    }
                                    Behavior on color {
                                        ColorAnimation { duration: 140 }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Sleek Volume / Brightness OSD pill (zero extra RAM, lazy-loaded)
    LazyLoader {
        active: root.osdOpen

        PanelWindow {
            id: osdWin

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-osd"
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            anchors {
                top: true
                right: true
            }
            margins {
                top: root.themeOsdTop
                right: 14
            }

            implicitWidth: root.osdLabel !== "" ? 276 : 256
            implicitHeight: root.osdLabel !== "" ? 58 : 46

            Rectangle {
                anchors.fill: parent
                radius: root.themeRadius
                color: root.themeBg
                border.width: 1
                border.color: root.osdMuted ? "#44f43f5e" : root.themeBorder

                // Subtle theme-synced top accent hairline
                Rectangle {
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 92
                    height: 2
                    radius: 1
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 0.35; color: root.themeAccent }
                        GradientStop { position: 0.65; color: root.themeAccentAlt }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 12

                    Text {
                        text: {
                            if (root.osdKind === "brightness") return "󰃠";
                            if (root.osdKind === "mic") return root.osdMuted ? "󰍭" : "󰍬";
                            if (root.osdMuted || root.osdValue === 0) return "󰝟";
                            if (root.osdValue < 35) return "󰕿";
                            if (root.osdValue < 70) return "󰖀";
                            return "󰕾";
                        }
                        color: root.osdMuted ? "#f43f5e" : "#eef4ff"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: root.osdLabel !== "" ? 19 : 17
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: root.osdLabel !== "" ? 6 : 0

                        RowLayout {
                            Layout.fillWidth: true
                            visible: root.osdLabel !== ""
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: root.osdLabel
                                color: "#a8b2c4"
                                font.family: "Inter"
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }

                            Text {
                                text: root.osdMuted ? "MUTE" : (root.osdValue + "%")
                                color: root.osdMuted ? "#f43f5e" : "#eef4ff"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                                font.bold: true
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            Rectangle {
                                Layout.fillWidth: true
                                height: 5
                                radius: 3
                                color: "#22FFFFFF"
                                clip: true

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    radius: 3
                                    width: root.osdMuted ? 0 : Math.round(parent.width * (root.osdValue / 100.0))
                                    color: root.osdKind === "brightness" ? "#eef4ff" : root.themeAccent

                                    Behavior on width {
                                        NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
                                    }
                                }
                            }

                            Text {
                                visible: root.osdLabel === ""
                                Layout.minimumWidth: 38
                                horizontalAlignment: Text.AlignRight
                                text: root.osdMuted ? "MUTE" : (root.osdValue + "%")
                                color: root.osdMuted ? "#f43f5e" : "#eef4ff"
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

    // Visual Theme Card Deck Picker (LazyLoaded = 0 KB RAM when closed)
    LazyLoader {
        active: root.pickerOpen

        PanelWindow {
            id: pickerWin

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-themepicker"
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
                id: pickerRoot
                anchors.fill: parent
                focus: true
                opacity: 0

                Component.onCompleted: {
                    opacity = 1;
                    pickerDeck.scale = 1.0;
                }

                Behavior on opacity {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                Keys.onLeftPressed: {
                    root.pickerIndex = (root.pickerIndex - 1 + root.themeCatalog.length) % root.themeCatalog.length;
                }
                Keys.onRightPressed: {
                    root.pickerIndex = (root.pickerIndex + 1) % root.themeCatalog.length;
                }
                Keys.onTabPressed: {
                    root.pickerIndex = (root.pickerIndex + 1) % root.themeCatalog.length;
                }
                Keys.onReturnPressed: root.selectThemeFromPicker(root.pickerIndex)
                Keys.onEnterPressed: root.selectThemeFromPicker(root.pickerIndex)
                Keys.onEscapePressed: root.pickerOpen = false
                Keys.onPressed: function(ev) {
                    if (ev.key === Qt.Key_H) {
                        root.pickerIndex = (root.pickerIndex - 1 + root.themeCatalog.length) % root.themeCatalog.length;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_L) {
                        root.pickerIndex = (root.pickerIndex + 1) % root.themeCatalog.length;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Space) {
                        root.selectThemeFromPicker(root.pickerIndex);
                        ev.accepted = true;
                    }
                }

                // Dimmed click-outside scrim
                Rectangle {
                    anchors.fill: parent
                    color: "#78040406"

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.pickerOpen = false
                    }
                }

                // Centered Visual Theme Deck (pure cards, zero hint slop)
                Rectangle {
                    id: pickerDeck
                    anchors.centerIn: parent
                    width: 1240
                    height: 256
                    radius: 16
                    color: "#E80A0A0D"
                    border.width: 1
                    border.color: "#1CFFFFFF"
                    scale: 0.94

                    Behavior on scale {
                        NumberAnimation { duration: 180; easing.type: Easing.OutExpo }
                    }

                    // Absorb clicks inside deck
                    MouseArea {
                        anchors.fill: parent
                    }

                    // Side-by-side miniature desktop preview cards
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 16

                            Repeater {
                                model: root.themeCatalog

                                delegate: Rectangle {
                                    id: tCard
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    readonly property bool selected: index === root.pickerIndex
                                    readonly property bool isCurrent: modelData.id === root.activeThemeId

                                    radius: 12
                                    color: selected ? "#FF141418" : "#CC0E0E12"
                                    border.width: selected ? 1.5 : 1
                                    border.color: selected ? modelData.accent : "#18FFFFFF"
                                    scale: selected ? 1.015 : 0.985

                                    Behavior on scale {
                                        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                                    }
                                    Behavior on border.color {
                                        ColorAnimation { duration: 140 }
                                    }

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 11

                                        // Miniature live desktop schematic preview
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            radius: 8
                                            color: "#060608"
                                            border.width: 1
                                            border.color: "#16FFFFFF"
                                            clip: true

                                            // Theme 1 (Flat matte bar + sharp 2px windows)
                                            Item {
                                                anchors.fill: parent
                                                visible: modelData.style === "flat"

                                                // Full-width flat black bar
                                                Rectangle {
                                                    anchors.top: parent.top
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    height: 15
                                                    color: "#000000"
                                                    border.width: 0

                                                    Rectangle {
                                                        anchors.bottom: parent.bottom
                                                        anchors.left: parent.left
                                                        anchors.right: parent.right
                                                        height: 1
                                                        color: "#1AFFFFFF"
                                                    }

                                                    // Left crimson crest + tiny app ticks
                                                    Rectangle {
                                                        x: 7; y: 5; width: 5; height: 5; radius: 1
                                                        color: "#dc2626"
                                                    }
                                                    Rectangle {
                                                        x: 18; y: 5; width: 10; height: 5; radius: 1
                                                        color: "#33FFFFFF"
                                                    }
                                                    // Center clock
                                                    Rectangle {
                                                        anchors.centerIn: parent
                                                        width: 28; height: 4; radius: 1
                                                        color: "#ece7df"
                                                    }
                                                    // Right status + bell
                                                    Rectangle {
                                                        anchors.right: parent.right
                                                        anchors.rightMargin: 8
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 24; height: 4; radius: 1
                                                        color: "#55FFFFFF"
                                                    }
                                                }

                                                // Sharp 2px tiled windows
                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.topMargin: 22
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    anchors.bottomMargin: 8
                                                    spacing: 5

                                                    Rectangle {
                                                        Layout.fillWidth: true
                                                        Layout.fillHeight: true
                                                        Layout.preferredWidth: 130
                                                        radius: 2
                                                        color: "#111115"
                                                        border.width: 1
                                                        border.color: "#66ece7df"

                                                        Rectangle {
                                                            x: 10; y: 12; width: 46; height: 4; radius: 1; color: "#dc2626"
                                                        }
                                                        Rectangle {
                                                            x: 10; y: 22; width: 78; height: 3; radius: 1; color: "#35FFFFFF"
                                                        }
                                                        Rectangle {
                                                            x: 10; y: 30; width: 62; height: 3; radius: 1; color: "#22FFFFFF"
                                                        }
                                                    }

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        Layout.fillHeight: true
                                                        Layout.preferredWidth: 90
                                                        spacing: 5

                                                        Rectangle {
                                                            Layout.fillWidth: true
                                                            Layout.fillHeight: true
                                                            radius: 2
                                                            color: "#0D0D10"
                                                            border.width: 1
                                                            border.color: "#1AFFFFFF"
                                                        }
                                                        Rectangle {
                                                            Layout.fillWidth: true
                                                            Layout.fillHeight: true
                                                            radius: 2
                                                            color: "#0D0D10"
                                                            border.width: 1
                                                            border.color: "#1AFFFFFF"
                                                        }
                                                    }
                                                }
                                            }

                                            // Theme 2 (Unified floating top glass bar + rounded windows + right calendar/notify drawer)
                                            Item {
                                                anchors.fill: parent
                                                visible: modelData.style === "floating"

                                                // Floating unified top bar
                                                Rectangle {
                                                    anchors.top: parent.top
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.topMargin: 6
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    height: 14
                                                    radius: 6
                                                    color: "#141419"
                                                    border.width: 1
                                                    border.color: "#22FFFFFF"

                                                    Row {
                                                        anchors.left: parent.left
                                                        anchors.leftMargin: 6
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        spacing: 4
                                                        Rectangle { width: 6; height: 6; radius: 3; color: "#f4f1ea" }
                                                        Rectangle { width: 14; height: 5; radius: 2; color: "#38FFFFFF" }
                                                    }

                                                    Rectangle {
                                                        anchors.centerIn: parent
                                                        width: 24; height: 4; radius: 2; color: "#f4f1ea"
                                                    }

                                                    Rectangle {
                                                        anchors.right: parent.right
                                                        anchors.rightMargin: 6
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 10; height: 6; radius: 3; color: "#f4f1ea"
                                                    }
                                                }

                                                // Rounded smoked-glass window + sleek right calendar/notification drawer
                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.topMargin: 25
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    anchors.bottomMargin: 8
                                                    spacing: 7

                                                    Rectangle {
                                                        Layout.fillWidth: true
                                                        Layout.fillHeight: true
                                                        Layout.preferredWidth: 130
                                                        radius: 8
                                                        color: "#141419"
                                                        border.width: 1
                                                        border.color: "#88f4f1ea"

                                                        Rectangle {
                                                            x: 10; y: 12; width: 48; height: 4; radius: 2; color: "#f4f1ea"
                                                        }
                                                        Rectangle {
                                                            x: 10; y: 22; width: 68; height: 3; radius: 2; color: "#33FFFFFF"
                                                        }
                                                    }

                                                    // Mini calendar + notification drawer preview
                                                    Rectangle {
                                                        Layout.fillWidth: true
                                                        Layout.fillHeight: true
                                                        Layout.preferredWidth: 90
                                                        radius: 8
                                                        color: "#101014"
                                                        border.width: 1
                                                        border.color: "#22FFFFFF"

                                                        ColumnLayout {
                                                            anchors.fill: parent
                                                            anchors.margins: 6
                                                            spacing: 4

                                                            Rectangle {
                                                                Layout.fillWidth: true
                                                                Layout.preferredHeight: 22
                                                                radius: 4
                                                                color: "#1A1A20"
                                                            }
                                                            Rectangle {
                                                                Layout.fillWidth: true
                                                                Layout.preferredHeight: 14
                                                                radius: 4
                                                                color: "#1A1A20"
                                                            }
                                                            Item { Layout.fillHeight: true }
                                                        }
                                                    }
                                                }
                                            }

                                            // Theme 3 (Kintsugi: real lacquer wallpaper + 3-island gold Dynamic Island + gold windows)
                                            Item {
                                                anchors.fill: parent
                                                visible: modelData.style === "kintsugi"

                                                Image {
                                                    anchors.fill: parent
                                                    source: "file:///home/mtm/.config/hypr-themes/kintsugi/wallpaper.jpg"
                                                    fillMode: Image.PreserveAspectCrop
                                                    mipmap: true
                                                }

                                                // Top 3 floating urushi & gold pills
                                                Item {
                                                    anchors.top: parent.top
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.topMargin: 6
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    height: 14

                                                    Rectangle {
                                                        anchors.left: parent.left
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 46; height: 13; radius: 5
                                                        color: "#D90B0A08"
                                                        border.width: 1; border.color: "#38d4b16a"
                                                        Rectangle {
                                                            x: 5; y: 4; width: 5; height: 5; radius: 2; color: "#d4b16a"
                                                        }
                                                    }

                                                    Rectangle {
                                                        anchors.centerIn: parent
                                                        width: 66; height: 13; radius: 5
                                                        color: "#EB0B0A08"
                                                        border.width: 1; border.color: "#66d4b16a"
                                                        Rectangle {
                                                            anchors.top: parent.top
                                                            anchors.horizontalCenter: parent.horizontalCenter
                                                            width: 34; height: 1; color: "#f0d79a"
                                                        }
                                                        Rectangle {
                                                            anchors.centerIn: parent
                                                            width: 28; height: 3; radius: 1; color: "#f3ece0"
                                                        }
                                                    }

                                                    Rectangle {
                                                        anchors.right: parent.right
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 42; height: 13; radius: 5
                                                        color: "#D90B0A08"
                                                        border.width: 1; border.color: "#38d4b16a"
                                                        Rectangle {
                                                            anchors.right: parent.right
                                                            anchors.rightMargin: 4
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            width: 10; height: 6; radius: 3; color: "#d4b16a"
                                                        }
                                                    }
                                                }

                                                // Gold-seamed translucent window on left, showing kintsugi gold seams on right
                                                Rectangle {
                                                    anchors.left: parent.left
                                                    anchors.top: parent.top
                                                    anchors.bottom: parent.bottom
                                                    anchors.topMargin: 26
                                                    anchors.leftMargin: 10
                                                    anchors.bottomMargin: 10
                                                    width: 126
                                                    radius: 8
                                                    color: "#CC0E0C09"
                                                    border.width: 1
                                                    border.color: "#AAd4b16a"

                                                    Rectangle {
                                                        x: 10; y: 12; width: 42; height: 4; radius: 2; color: "#d4b16a"
                                                    }
                                                    Rectangle {
                                                        x: 10; y: 22; width: 72; height: 3; radius: 2; color: "#44f3ece0"
                                                    }
                                                    Rectangle {
                                                        x: 10; y: 30; width: 54; height: 3; radius: 2; color: "#28f3ece0"
                                                    }
                                                }
                                            }

                                            // Theme 4 (Nordic Frost: edge-to-edge slate bar + workspace pills + cool slate windows)
                                            Item {
                                                anchors.fill: parent
                                                visible: modelData.style === "nordic"

                                                Rectangle {
                                                    anchors.fill: parent
                                                    color: "#0c1016"
                                                }

                                                Rectangle {
                                                    anchors.top: parent.top
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    height: 15
                                                    color: "#121822"

                                                    Rectangle {
                                                        anchors.bottom: parent.bottom
                                                        anchors.left: parent.left
                                                        anchors.right: parent.right
                                                        height: 1
                                                        color: "#28A8C7E0"
                                                    }

                                                    Row {
                                                        x: 8; anchors.verticalCenter: parent.verticalCenter
                                                        spacing: 3
                                                        Rectangle { width: 12; height: 4; radius: 2; color: "#7aa2c4" }
                                                        Rectangle { width: 4; height: 4; radius: 2; color: "#5e758d" }
                                                        Rectangle { width: 4; height: 4; radius: 2; color: "#344456" }
                                                    }

                                                    Rectangle {
                                                        anchors.centerIn: parent
                                                        width: 34; height: 8; radius: 3
                                                        color: "#1CA8C7E0"
                                                    }

                                                    Rectangle {
                                                        anchors.right: parent.right
                                                        anchors.rightMargin: 8
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 12; height: 6; radius: 3; color: "#7aa2c4"
                                                    }
                                                }

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.topMargin: 22
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    anchors.bottomMargin: 8
                                                    spacing: 6

                                                    Rectangle {
                                                        Layout.fillWidth: true
                                                        Layout.fillHeight: true
                                                        Layout.preferredWidth: 110
                                                        radius: 6
                                                        color: "#141b25"
                                                        border.width: 1
                                                        border.color: "#887aa2c4"

                                                        Rectangle { x: 10; y: 12; width: 44; height: 4; radius: 2; color: "#7aa2c4" }
                                                        Rectangle { x: 10; y: 22; width: 68; height: 3; radius: 1; color: "#38e5ecf4" }
                                                        Rectangle { x: 10; y: 30; width: 50; height: 3; radius: 1; color: "#22e5ecf4" }
                                                    }

                                                    Rectangle {
                                                        Layout.fillWidth: true
                                                        Layout.fillHeight: true
                                                        Layout.preferredWidth: 68
                                                        radius: 6
                                                        color: "#11161f"
                                                        border.width: 1
                                                        border.color: "#1EE5ECF4"
                                                    }
                                                }
                                            }

                                            // Theme 5 (Matcha: warm moss windows + bottom floating sage dock)
                                            Item {
                                                anchors.fill: parent
                                                visible: modelData.style === "matcha"

                                                Rectangle {
                                                    anchors.fill: parent
                                                    color: "#0e1310"
                                                }

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.topMargin: 8
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    anchors.bottomMargin: 26
                                                    spacing: 6

                                                    Rectangle {
                                                        Layout.fillWidth: true
                                                        Layout.fillHeight: true
                                                        Layout.preferredWidth: 108
                                                        radius: 7
                                                        color: "#161d19"
                                                        border.width: 1
                                                        border.color: "#888fb596"

                                                        Rectangle { x: 10; y: 12; width: 44; height: 4; radius: 2; color: "#8fb596" }
                                                        Rectangle { x: 10; y: 22; width: 66; height: 3; radius: 1; color: "#38e6e2d3" }
                                                        Rectangle { x: 10; y: 30; width: 48; height: 3; radius: 1; color: "#22e6e2d3" }
                                                    }

                                                    Rectangle {
                                                        Layout.fillWidth: true
                                                        Layout.fillHeight: true
                                                        Layout.preferredWidth: 70
                                                        radius: 7
                                                        color: "#121814"
                                                        border.width: 1
                                                        border.color: "#1CE6E2D3"
                                                    }
                                                }

                                                Rectangle {
                                                    anchors.bottom: parent.bottom
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.bottomMargin: 6
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    height: 15
                                                    radius: 6
                                                    color: "#18211c"
                                                    border.width: 1
                                                    border.color: "#388FB596"

                                                    Rectangle {
                                                        x: 6; anchors.verticalCenter: parent.verticalCenter
                                                        width: 10; height: 6; radius: 3; color: "#8fb596"
                                                    }
                                                    Row {
                                                        anchors.centerIn: parent
                                                        spacing: 4
                                                        Rectangle { width: 8; height: 8; radius: 3; color: "#368FB596" }
                                                        Rectangle { width: 8; height: 8; radius: 3; color: "#8fb596" }
                                                        Rectangle { width: 8; height: 8; radius: 3; color: "#24E6E2D3" }
                                                    }
                                                    Rectangle {
                                                        anchors.right: parent.right
                                                        anchors.rightMargin: 6
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 14; height: 5; radius: 2; color: "#66e6e2d3"
                                                    }
                                                }
                                            }
                                        }

                                        // Bottom metadata row: index + title + Japanese mark + swatches
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Text {
                                                text: modelData.num
                                                color: tCard.selected ? modelData.accent : "#5a5752"
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.pixelSize: 11
                                                font.bold: true
                                            }

                                            Text {
                                                text: modelData.name
                                                color: tCard.selected ? "#f4f1ea" : "#9e9a93"
                                                font.family: "Inter"
                                                font.pixelSize: 13
                                                font.bold: true
                                            }

                                            Text {
                                                text: modelData.jp
                                                color: "#68655f"
                                                font.family: "Noto Sans CJK JP"
                                                font.pixelSize: 12
                                            }

                                            Rectangle {
                                                visible: tCard.isCurrent
                                                Layout.preferredWidth: 6
                                                Layout.preferredHeight: 6
                                                radius: 3
                                                color: modelData.accent
                                            }

                                            Item { Layout.fillWidth: true }

                                            // Real palette swatches
                                            Row {
                                                spacing: 4
                                                Repeater {
                                                    model: modelData.swatches
                                                    delegate: Rectangle {
                                                        width: 10
                                                        height: 10
                                                        radius: 5
                                                        color: modelData
                                                        border.width: 1
                                                        border.color: "#30FFFFFF"
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: root.pickerIndex = index
                                        onClicked: root.selectThemeFromPicker(index)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

    // Minimal Smoked-Glass Crossfade Veil (LazyLoaded = 0 KB RAM when idle)
    LazyLoader {
        active: root.transitionActive

        PanelWindow {
            id: morphWin

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-transition"
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Item {
                id: morphStage
                anchors.fill: parent
                opacity: 0

                Component.onCompleted: opacity = 1

                Connections {
                    target: root
                    function onTransitionClosingChanged() {
                        if (root.transitionClosing) {
                            morphStage.opacity = 0;
                            markGlyph.scale = 1.08;
                        }
                    }
                }

                Behavior on opacity {
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                Rectangle {
                    anchors.fill: parent
                    color: "#8C060608"
                }

                Text {
                    id: markGlyph
                    anchors.centerIn: parent
                    text: root.transitionMark
                    color: "#B8f4f1ea"
                    font.family: "Noto Sans CJK JP"
                    font.pixelSize: 44
                    font.bold: true
                    scale: 0.92

                    Component.onCompleted: scale = 1.0

                    Behavior on scale {
                        NumberAnimation { duration: 240; easing.type: Easing.OutExpo }
                    }
                }
            }
        }
    }
}
