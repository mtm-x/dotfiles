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
    property color themeFgOnAccent: "#ffffff"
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
            name: "Velvet",
            jp: "紫",
            style: "kintsugi",
            barBg: "#0b0b0f",
            winBg: "#14141c",
            winRadius: 14,
            accent: "#9a8ec2",
            fg: "#ebe9f2",
            swatches: ["#0b0b0f", "#181822", "#ebe9f2", "#9a8ec2"]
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
        },
        {
            id: "terracotta",
            num: "06",
            name: "Terracotta",
            jp: "陶",
            style: "terracotta",
            barBg: "#140f0c",
            winBg: "#1e1612",
            winRadius: 8,
            accent: "#d97757",
            fg: "#f2e9df",
            swatches: ["#140f0c", "#261b15", "#e8b88a", "#d97757"]
        },
        {
            id: "yozakura",
            num: "07",
            name: "Yozakura",
            jp: "桜",
            style: "yozakura",
            barBg: "#0e0b10",
            winBg: "#18121c",
            winRadius: 9,
            accent: "#dfa3b7",
            fg: "#f5eef2",
            swatches: ["#0e0b10", "#1e1624", "#f5eef2", "#dfa3b7"]
        }
    ]

    // Subtle smoked-glass crossfade veil (LazyLoaded = 0 KB RAM when idle)
    property bool transitionActive: false
    property bool transitionClosing: false
    property string transitionMark: ""

    function applyThemePreset(id) {
        if (id === "terracotta") {
            root.activeThemeId = "terracotta";
            root.themeAccent = "#d97757";
            root.themeAccentAlt = "#8a4630";
            root.themeAccentAura = "#34d97757";
            root.themeAccentPill = "#EBd97757";
            root.themeFgOnAccent = "#140f0c";
            root.themeBg = "#E6140F0C";
            root.themeCardBg = "#FF1E1612";
            root.themeCardIdleBg = "#CC16100D";
            root.themeBorder = "#2CD97757";
            root.themeOsdTop = 52;
            root.themeRadius = 12;
        } else if (id === "yozakura") {
            root.activeThemeId = "yozakura";
            root.themeAccent = "#dfa3b7";
            root.themeAccentAlt = "#6e4556";
            root.themeAccentAura = "#34dfa3b7";
            root.themeAccentPill = "#EBdfa3b7";
            root.themeFgOnAccent = "#0e0b10";
            root.themeBg = "#E60E0B10";
            root.themeCardBg = "#FF18121C";
            root.themeCardIdleBg = "#CC120E16";
            root.themeBorder = "#2CDFA3B7";
            root.themeOsdTop = 52;
            root.themeRadius = 16;
        } else if (id === "nordic") {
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
            root.themeOsdTop = 54;
            root.themeRadius = 14;
        } else if (id === "kintsugi") {
            root.activeThemeId = "kintsugi";
            root.themeAccent = "#9a8ec2";
            root.themeAccentAlt = "#5a5378";
            root.themeAccentAura = "#289a8ec2";
            root.themeAccentPill = "#EB9a8ec2";
            root.themeFgOnAccent = "#0b0b0f";
            root.themeBg = "#EB0B0B0F";
            root.themeCardBg = "#FF14141C";
            root.themeCardIdleBg = "#CC101016";
            root.themeBorder = "#249A8EC2";
            root.themeOsdTop = 52;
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
            root.themeFgOnAccent = "#ffffff";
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
        switchThemeProc.running = false;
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

    Process {
        id: musicProc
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
        else if (id === "kintsugi") defaultMark = "紫";
        else if (id === "nordic") defaultMark = "霜";
        else if (id === "matcha") defaultMark = "茶";
        else if (id === "terracotta") defaultMark = "陶";
        else if (id === "yozakura") defaultMark = "桜";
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

    function showOsd(kind, value, muted, label) {
        osdOverlay.display(kind, value, muted, label);
    }

    function resolveIcon(appClass) {
        if (!appClass) return "";
        // Custom kitty classes (session-manager kitty-ws-N, scratchpads) -> kitty icon
        appClass = /^(kitty-ws-.+|kitty-session.*|floating-kitty|cliamp-scratchpad|bluetui-window|nmtui-window|tty-clock-window)$/i.test(appClass) ? "kitty" : appClass;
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
            var appClass = ipc.class || ipc.initialClass || (t.wayland ? (t.wayland.appId || "") : "");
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
        Qt.callLater(function() {
            if (!root.open)
                root.items = [];
        });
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
        Qt.callLater(function() {
            if (!root.open)
                root.items = [];
        });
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
        target: "caffeine"

        function toggle(): void {
            root.toggleCaffeine();
        }

        function status(): string {
            return root.caffeineActive ? "on" : "off";
        }
    }

    property bool caffeineActive: false

    function setCaffeine(en) {
        root.caffeineActive = en;
        saveCaffeineProc.running = false;
        saveCaffeineProc.command = [
            "sh", "-c",
            "mkdir -p \"$HOME/.config/hypr-themes\" && printf '%s\\n' \"$1\" > \"$HOME/.config/hypr-themes/caffeine\"",
            "sh", en ? "1" : "0"
        ];
        saveCaffeineProc.running = true;
    }

    function toggleCaffeine() {
        root.setCaffeine(!root.caffeineActive);
    }

    Process {
        id: initCaffeineProc
        running: true
        command: ["sh", "-c", "cat \"$HOME/.config/hypr-themes/caffeine\" 2>/dev/null || echo 0"]
        stdout: SplitParser {
            onRead: function(line) {
                root.caffeineActive = (line.trim() === "1");
            }
        }
    }

    Process { id: saveCaffeineProc; running: false }

    Process {
        id: caffeineProc
        running: root.caffeineActive
        command: ["systemd-inhibit", "--what=idle", "--who=Caffeine", "--why=Caffeine mode active", "--mode=block", "sleep", "infinity"]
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
            if (terracottaBarLoader.item) terracottaBarLoader.item.toggleBar();
            else if (yozakuraBarLoader.item) yozakuraBarLoader.item.toggleBar();
            else if (kintsugiBarLoader.item) kintsugiBarLoader.item.toggleBar();
            else if (nordicBarLoader.item) nordicBarLoader.item.toggleBar();
            else if (matchaBarLoader.item) matchaBarLoader.item.toggleBar();
            else if (topBarLoader.item) topBarLoader.item.toggleBar();
        }
    }

    // Legacy TopBar (Sumi-Ink · Monolith — LazyLoaded only when active)
    LazyLoader {
        id: topBarLoader
        active: root.activeThemeId === "sumi-ink" || root.activeThemeId === "monolith"

        TopBar {
            themeId: root.activeThemeId
            unreadCount: notifyCenter.history.length
            dndActive: notifyCenter.dnd
            noPopupsActive: notifyCenter.noPopups
            caffeineActive: root.caffeineActive
            onToggleCaffeine: root.toggleCaffeine()
            focusLabel: focusPanel.barLabel
            focusRunning: focusPanel.running
            onToggleFocus: focusPanel.toggle()
            onToggleFocusRun: focusPanel.toggleRun()
            onToggleNotifications: notifyCenter.toggleDrawer()
            onToggleDnd: notifyCenter.toggleDnd()
            onToggleAudio: audioPanel.toggle()
            onToggleWifi: wifiPanel.toggle()
            onToggleClock: clockOverlay.toggle()
            onToggleMusic: {
                musicProc.running = false;
                musicProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/music-scratchpad.sh\""];
                musicProc.running = true;
            }
            onOpenThemePicker: root.openThemePicker()
            onToggleTheme: {
                switchThemeProc.running = false;
                switchThemeProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/theme-switch.sh\" --toggle"];
                switchThemeProc.running = true;
            }
            onOpenTrayMenu: function(item, ax) { trayMenu.openFor(item, ax); }
            onMediaHoverEnter: function(scr, ax, by) { mediaPopup.enterBar(scr, ax, by); }
            onMediaHoverExit: mediaPopup.leaveBar()
        }
    }

    // Theme 3: Kintsugi Seiji Architectural Ledger Top Bar (LazyLoaded — 0 KB when inactive)
    LazyLoader {
        id: kintsugiBarLoader
        active: root.activeThemeId === "kintsugi"

        KintsugiBar {
            unreadCount: notifyCenter.history.length
            dndActive: notifyCenter.dnd
            noPopupsActive: notifyCenter.noPopups
            caffeineActive: root.caffeineActive
            onToggleCaffeine: root.toggleCaffeine()
            focusLabel: focusPanel.barLabel
            focusRunning: focusPanel.running
            onToggleFocus: focusPanel.toggle()
            onToggleFocusRun: focusPanel.toggleRun()
            onToggleNotifications: notifyCenter.toggleDrawer()
            onToggleDnd: notifyCenter.toggleDnd()
            onToggleAudio: audioPanel.toggle()
            onToggleWifi: wifiPanel.toggle()
            onToggleClock: clockOverlay.toggle()
            onToggleMusic: {
                musicProc.running = false;
                musicProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/music-scratchpad.sh\""];
                musicProc.running = true;
            }
            onOpenThemePicker: root.openThemePicker()
            onToggleTheme: {
                switchThemeProc.running = false;
                switchThemeProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/theme-switch.sh\" --toggle"];
                switchThemeProc.running = true;
            }
            onOpenTrayMenu: function(item, ax) { trayMenu.openFor(item, ax); }
            onMediaHoverEnter: function(scr, ax, by) { mediaPopup.enterBar(scr, ax, by); }
            onMediaHoverExit: mediaPopup.leaveBar()
        }
    }

    // Theme 4: Nordic Frost Top Bar (LazyLoaded — 0 KB when inactive)
    LazyLoader {
        id: nordicBarLoader
        active: root.activeThemeId === "nordic"

        NordicBar {
            unreadCount: notifyCenter.history.length
            dndActive: notifyCenter.dnd
            noPopupsActive: notifyCenter.noPopups
            caffeineActive: root.caffeineActive
            onToggleCaffeine: root.toggleCaffeine()
            focusLabel: focusPanel.barLabel
            focusRunning: focusPanel.running
            onToggleFocus: focusPanel.toggle()
            onToggleFocusRun: focusPanel.toggleRun()
            onToggleNotifications: notifyCenter.toggleDrawer()
            onToggleDnd: notifyCenter.toggleDnd()
            onToggleAudio: audioPanel.toggle()
            onToggleWifi: wifiPanel.toggle()
            onToggleClock: clockOverlay.toggle()
            onToggleMusic: {
                musicProc.running = false;
                musicProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/music-scratchpad.sh\""];
                musicProc.running = true;
            }
            onOpenThemePicker: root.openThemePicker()
            onToggleTheme: {
                switchThemeProc.running = false;
                switchThemeProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/theme-switch.sh\" --toggle"];
                switchThemeProc.running = true;
            }
            onOpenTrayMenu: function(item, ax) { trayMenu.openFor(item, ax); }
            onMediaHoverEnter: function(scr, ax, by) { mediaPopup.enterBar(scr, ax, by); }
            onMediaHoverExit: mediaPopup.leaveBar()
        }
    }

    // Theme 5: Matcha Slate Top Dock Bar (LazyLoaded — 0 KB when inactive)
    LazyLoader {
        id: matchaBarLoader
        active: root.activeThemeId === "matcha"

        MatchaBar {
            unreadCount: notifyCenter.history.length
            dndActive: notifyCenter.dnd
            noPopupsActive: notifyCenter.noPopups
            caffeineActive: root.caffeineActive
            onToggleCaffeine: root.toggleCaffeine()
            focusLabel: focusPanel.barLabel
            focusRunning: focusPanel.running
            onToggleFocus: focusPanel.toggle()
            onToggleFocusRun: focusPanel.toggleRun()
            onToggleNotifications: notifyCenter.toggleDrawer()
            onToggleDnd: notifyCenter.toggleDnd()
            onToggleAudio: audioPanel.toggle()
            onToggleWifi: wifiPanel.toggle()
            onToggleClock: clockOverlay.toggle()
            onToggleMusic: {
                musicProc.running = false;
                musicProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/music-scratchpad.sh\""];
                musicProc.running = true;
            }
            onOpenThemePicker: root.openThemePicker()
            onToggleTheme: {
                switchThemeProc.running = false;
                switchThemeProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/theme-switch.sh\" --toggle"];
                switchThemeProc.running = true;
            }
            onOpenTrayMenu: function(item, ax) { trayMenu.openFor(item, ax); }
            onMediaHoverEnter: function(scr, ax, by) { mediaPopup.enterBar(scr, ax, by); }
            onMediaHoverExit: mediaPopup.leaveBar()
        }
    }

    // Theme 6: Terracotta Kiln-Clay Top Bar (LazyLoaded — 0 KB when inactive)
    LazyLoader {
        id: terracottaBarLoader
        active: root.activeThemeId === "terracotta"

        TerracottaBar {
            unreadCount: notifyCenter.history.length
            dndActive: notifyCenter.dnd
            noPopupsActive: notifyCenter.noPopups
            caffeineActive: root.caffeineActive
            onToggleCaffeine: root.toggleCaffeine()
            focusLabel: focusPanel.barLabel
            focusRunning: focusPanel.running
            onToggleFocus: focusPanel.toggle()
            onToggleFocusRun: focusPanel.toggleRun()
            onToggleNotifications: notifyCenter.toggleDrawer()
            onToggleDnd: notifyCenter.toggleDnd()
            onToggleAudio: audioPanel.toggle()
            onToggleWifi: wifiPanel.toggle()
            onToggleClock: clockOverlay.toggle()
            onToggleMusic: {
                musicProc.running = false;
                musicProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/music-scratchpad.sh\""];
                musicProc.running = true;
            }
            onOpenThemePicker: root.openThemePicker()
            onToggleTheme: {
                switchThemeProc.running = false;
                switchThemeProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/theme-switch.sh\" --toggle"];
                switchThemeProc.running = true;
            }
            onOpenTrayMenu: function(item, ax) { trayMenu.openFor(item, ax); }
            onMediaHoverEnter: function(scr, ax, by) { mediaPopup.enterBar(scr, ax, by); }
            onMediaHoverExit: mediaPopup.leaveBar()
        }
    }

    // Theme 7: Yozakura Night-Blossom Capsule Top Bar (LazyLoaded — 0 KB when inactive)
    LazyLoader {
        id: yozakuraBarLoader
        active: root.activeThemeId === "yozakura"

        YozakuraBar {
            unreadCount: notifyCenter.history.length
            dndActive: notifyCenter.dnd
            noPopupsActive: notifyCenter.noPopups
            caffeineActive: root.caffeineActive
            onToggleCaffeine: root.toggleCaffeine()
            focusLabel: focusPanel.barLabel
            focusRunning: focusPanel.running
            onToggleFocus: focusPanel.toggle()
            onToggleFocusRun: focusPanel.toggleRun()
            onToggleNotifications: notifyCenter.toggleDrawer()
            onToggleDnd: notifyCenter.toggleDnd()
            onToggleAudio: audioPanel.toggle()
            onToggleWifi: wifiPanel.toggle()
            onToggleClock: clockOverlay.toggle()
            onToggleMusic: {
                musicProc.running = false;
                musicProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/music-scratchpad.sh\""];
                musicProc.running = true;
            }
            onOpenThemePicker: root.openThemePicker()
            onToggleTheme: {
                switchThemeProc.running = false;
                switchThemeProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/theme-switch.sh\" --toggle"];
                switchThemeProc.running = true;
            }
            onOpenTrayMenu: function(item, ax) { trayMenu.openFor(item, ax); }
            onMediaHoverEnter: function(scr, ax, by) { mediaPopup.enterBar(scr, ax, by); }
            onMediaHoverExit: mediaPopup.leaveBar()
        }
    }

    // Hover Media Quick-Controls Dropdown (LazyLoaded = 0 KB idle RAM, shared across all 7 themes)
    MediaPopup {
        id: mediaPopup
        themeId: root.activeThemeId
        accentColor: root.themeAccent
        accentAlt: root.themeAccentAlt
        accentAura: root.themeAccentAura
        fgOnAccent: root.themeFgOnAccent
        bgColor: root.themeBg
        borderColor: root.themeBorder
        panelRadius: root.themeRadius
        onToggleMusic: {
            musicProc.running = false;
            musicProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/music-scratchpad.sh\""];
            musicProc.running = true;
        }
    }

    IpcHandler {
        target: "media"

        function toggle(): void {
            mediaPopup.closeNow();
            mediaStudio.toggle();
        }

        function open(): void {
            mediaPopup.closeNow();
            mediaStudio.openStudio();
        }

        function close(): void {
            mediaStudio.close();
        }

        function mode(m: string): void {
            if (m === "bars" || m === "wave" || m === "radial")
                mediaStudio.setMode(m);
            else
                mediaStudio.cycleMode();
        }
    }

    // Dedicated Animated Music Visualizer Studio (SUPER + SHIFT + M — LazyLoaded = 0 KB idle RAM)
    MediaStudio {
        id: mediaStudio
        themeId: root.activeThemeId
        accentColor: root.themeAccent
        accentAlt: root.themeAccentAlt
        accentAura: root.themeAccentAura
        fgOnAccent: root.themeFgOnAccent
        bgColor: root.themeBg
        borderColor: root.themeBorder
        panelRadius: root.themeRadius
        onToggleMusic: {
            musicProc.running = false;
            musicProc.command = ["sh", "-c", "\"$HOME/.config/personal_scripts/music-scratchpad.sh\""];
            musicProc.running = true;
        }
    }

    // Native System Tray Context Menu (LazyLoaded = 0 KB idle RAM, shared across all 7 themes)
    TrayMenu {
        id: trayMenu
        themeId: root.activeThemeId
        accentColor: root.themeAccent
        fgOnAccent: root.themeFgOnAccent
        bgColor: root.themeBg
        borderColor: root.themeBorder
        panelRadius: root.themeRadius
        topMargin: root.themeOsdTop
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

        function noPopups(): void {
            notifyCenter.toggleNoPopups();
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

        function setStyle(styleId: string): void {
            powerMenu.activeStyle = styleId;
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

    // Native Theme-Adaptive Application Launcher (SUPER + A — LazyLoaded = 0 KB idle RAM)
    IpcHandler {
        target: "launcher"

        function toggle(): void {
            appLauncher.toggle("");
        }

        function mode(m: string): void {
            appLauncher.toggle(m);
        }

        function close(): void {
            appLauncher.close();
        }

        function syncWall(): void {
            appLauncher.syncWall();
        }
    }

    AppLauncher {
        id: appLauncher
        themeId: root.activeThemeId
        accentColor: root.themeAccent
        accentAlt: root.themeAccentAlt
        fgOnAccent: root.themeFgOnAccent
        borderColor: root.themeBorder
        panelRadius: root.themeRadius
    }

    // Native QML File Chooser (xdg-desktop-portal FileChooser backend — LazyLoaded = 0 KB idle RAM)
    IpcHandler {
        target: "filechooser"

        function open(reqFile: string): void {
            fileChooserPanel.openFromRequest(reqFile);
        }

        function standalone(startDir: string): void {
            fileChooserPanel.openStandalone(startDir);
        }

        function cancel(reqId: string): void {
            fileChooserPanel.cancelRequest(reqId);
        }

        function ping(): string {
            return "ok";
        }
    }

    FileChooserPanel {
        id: fileChooserPanel
        themeId: root.activeThemeId
        accentColor: root.themeAccent
        accentAlt: root.themeAccentAlt
        fgOnAccent: root.themeFgOnAccent
        borderColor: root.themeBorder
        panelRadius: root.themeRadius
    }

    // Standalone Tileable QML File Manager (SUPER + ALT + E — LazyLoaded = 0 KB idle RAM)
    IpcHandler {
        target: "files"

        function toggle(startDir: string): void {
            fileManagerWindow.toggle(startDir);
        }

        function open(startDir: string): void {
            fileManagerWindow.openManager(startDir);
        }

        function close(): void {
            fileManagerWindow.close();
        }
    }

    FileManagerWindow {
        id: fileManagerWindow
        themeId: root.activeThemeId
        accentColor: root.themeAccent
        accentAlt: root.themeAccentAlt
        fgOnAccent: root.themeFgOnAccent
        borderColor: root.themeBorder
        panelRadius: root.themeRadius
    }

    // Productivity: Focus Hub (Pomodoro Timer + Persistent Task Manager — LazyLoaded = 0 KB idle)
    IpcHandler {
        target: "focus"

        function toggle(): void {
            focusPanel.toggle();
        }

        function toggleRun(): void {
            focusPanel.toggleRun();
        }

        function close(): void {
            focusPanel.close();
        }
    }

    FocusPanel {
        id: focusPanel
        themeId: root.activeThemeId
        accentColor: root.themeAccent
        fgOnAccent: root.themeFgOnAccent
        bgColor: root.themeBg
        borderColor: root.themeBorder
        panelRadius: root.themeRadius
        onRequestDnd: function(enable) {
            notifyCenter.setDnd(enable);
        }
    }

    // Productivity: Quick-Capture Scratchpad Notes (3 persistent tabs — LazyLoaded = 0 KB idle)
    IpcHandler {
        target: "notes"

        function toggle(): void {
            notesPanel.toggle();
        }

        function close(): void {
            notesPanel.close();
        }
    }

    NotesPanel {
        id: notesPanel
        themeId: root.activeThemeId
        accentColor: root.themeAccent
        fgOnAccent: root.themeFgOnAccent
        borderColor: root.themeBorder
        panelRadius: root.themeRadius
    }

    // Session Manager: Save/Restore Hyprland + Kitty + Vim Snapshots & Profiles (LazyLoaded = 0 KB idle)
    IpcHandler {
        target: "session"

        function toggle(): void {
            sessionPanel.toggle();
        }

        function open(): void {
            sessionPanel.openPanel();
        }

        function close(): void {
            sessionPanel.close();
        }

        function quickSave(): void {
            sessionPanel.quickSave();
        }
    }

    SessionPanel {
        id: sessionPanel
        themeId: root.activeThemeId
        accentColor: root.themeAccent
        fgOnAccent: root.themeFgOnAccent
        borderColor: root.themeBorder
        panelRadius: root.themeRadius
    }

    IpcHandler {
        target: "clock"

        function toggle(): void {
            clockOverlay.toggle();
        }

        function picker(): void {
            clockOverlay.openPicker();
        }

        function close(): void {
            clockOverlay.close();
        }

        function setStyle(styleId: string): void {
            clockOverlay.clockStyle = styleId;
        }
    }

    ClockOverlay {
        id: clockOverlay
        themeId: root.activeThemeId
        accentColor: root.themeAccent
        fgOnAccent: root.themeFgOnAccent
        borderColor: root.themeBorder
    }

    // Redesigned Kinetic Volume / Brightness / Mic OSD (LazyLoaded = 0 KB idle RAM)
    OsdOverlay {
        id: osdOverlay
        accentColor: root.themeAccent
        bgColor: root.themeBg
        borderColor: root.themeBorder
    }

    IpcHandler {
        target: "keybinds"

        function toggle(): void {
            keybindsPanel.toggle();
        }

        function close(): void {
            keybindsPanel.close();
        }
    }

    // Visual Live Keybindings Sheet (SUPER + / — LazyLoaded = 0 KB idle RAM)
    KeybindsPanel {
        id: keybindsPanel
        themeId: root.activeThemeId
        accentColor: root.themeAccent
        fgOnAccent: root.themeFgOnAccent
        bgColor: root.themeBg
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
                opacity: 0.85
                scale: 0.96

                Component.onCompleted: {
                    opacity = 1;
                    scale = 1.0;
                }

                Behavior on opacity {
                    NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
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

    // Visual Theme Card Deck Picker (LazyLoaded = 0 KB RAM when closed)
    LazyLoader {
        active: root.pickerOpen

        PanelWindow {
            id: pickerWin

            property bool _focusReleased: false
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-themepicker"
            WlrLayershell.keyboardFocus: pickerWin._focusReleased ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            Timer {
                interval: 60
                running: true
                onTriggered: pickerWin._focusReleased = true
            }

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
                    } else if (ev.key === Qt.Key_1) { root.selectThemeFromPicker(0); ev.accepted = true; }
                    else if (ev.key === Qt.Key_2) { root.selectThemeFromPicker(1); ev.accepted = true; }
                    else if (ev.key === Qt.Key_3) { root.selectThemeFromPicker(2); ev.accepted = true; }
                    else if (ev.key === Qt.Key_4) { root.selectThemeFromPicker(3); ev.accepted = true; }
                    else if (ev.key === Qt.Key_5) { root.selectThemeFromPicker(4); ev.accepted = true; }
                    else if (ev.key === Qt.Key_6) { root.selectThemeFromPicker(5); ev.accepted = true; }
                    else if (ev.key === Qt.Key_7) { root.selectThemeFromPicker(6); ev.accepted = true; }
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
                    width: Math.min(pickerWin.width - 64, 1680)
                    height: 248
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
                        anchors.margins: 14
                        spacing: 12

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

                                            // Theme 3 (Velvet Indigo: midnight indigo + electric lavender floating islands + sculpted 14px windows)
                                            Item {
                                                anchors.fill: parent
                                                visible: modelData.style === "kintsugi"

                                                Rectangle {
                                                    anchors.fill: parent
                                                    gradient: Gradient {
                                                        orientation: Gradient.Vertical
                                                        GradientStop { position: 0.0; color: "#14131c" }
                                                        GradientStop { position: 1.0; color: "#0b0b0f" }
                                                    }
                                                }

                                                // Floating 3-island calm obsidian bar
                                                Row {
                                                    anchors.top: parent.top
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.topMargin: 6
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    spacing: 6

                                                    Rectangle {
                                                        width: 58; height: 12; radius: 6
                                                        color: "#E80B0B0F"; border.width: 1; border.color: "#339A8EC2"
                                                        Row {
                                                            anchors.centerIn: parent; spacing: 4
                                                            Rectangle { width: 5; height: 5; radius: 2.5; color: "#9a8ec2" }
                                                            Rectangle { width: 12; height: 3; radius: 1.5; color: "#9a8ec2"; anchors.verticalCenter: parent.verticalCenter }
                                                            Rectangle { width: 6; height: 3; radius: 1.5; color: "#44ebe9f2"; anchors.verticalCenter: parent.verticalCenter }
                                                        }
                                                    }
                                                    Rectangle {
                                                        width: 48; height: 12; radius: 6
                                                        color: "#E80B0B0F"; border.width: 1; border.color: "#339A8EC2"
                                                        Rectangle { anchors.centerIn: parent; width: 22; height: 3; radius: 1.5; color: "#ebe9f2" }
                                                    }
                                                    Rectangle {
                                                        width: 52; height: 12; radius: 6
                                                        color: "#E80B0B0F"; border.width: 1; border.color: "#339A8EC2"
                                                        Row {
                                                            anchors.centerIn: parent; spacing: 4
                                                            Rectangle { width: 10; height: 3; radius: 1.5; color: "#c0b8d8" }
                                                            Rectangle { width: 10; height: 3; radius: 1.5; color: "#9a8ec2" }
                                                        }
                                                    }
                                                }

                                                // Sculpted rounded Velvet preview window
                                                Rectangle {
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.top: parent.top
                                                    anchors.bottom: parent.bottom
                                                    anchors.topMargin: 24
                                                    anchors.leftMargin: 10
                                                    anchors.rightMargin: 10
                                                    anchors.bottomMargin: 10
                                                    radius: 10
                                                    color: "#D814141C"
                                                    border.width: 1
                                                    border.color: "#669A8EC2"

                                                    Rectangle {
                                                        x: 11; y: 12; width: 46; height: 4; radius: 2; color: "#9a8ec2"
                                                    }
                                                    Rectangle {
                                                        x: 11; y: 22; width: 84; height: 3; radius: 1.5; color: "#44ebe9f2"
                                                    }
                                                    Rectangle {
                                                        x: 11; y: 30; width: 60; height: 3; radius: 1.5; color: "#34c0b8d8"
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

                                            // Theme 5 (Matcha: top floating sage bar + warm moss windows)
                                            Item {
                                                anchors.fill: parent
                                                visible: modelData.style === "matcha"

                                                Rectangle {
                                                    anchors.fill: parent
                                                    color: "#0e1310"
                                                }

                                                Rectangle {
                                                    anchors.top: parent.top
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.topMargin: 6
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

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.topMargin: 27
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    anchors.bottomMargin: 8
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
                                            }

                                            // Theme 6 (Terracotta: warm kiln-clay wallpaper + Roman rail top bar)
                                            Item {
                                                anchors.fill: parent
                                                visible: modelData.style === "terracotta"

                                                Image {
                                                    anchors.fill: parent
                                                    source: "file:///home/mtm/.config/hypr-themes/terracotta/banner.jpg"
                                                    fillMode: Image.PreserveAspectCrop
                                                    asynchronous: true
                                                    opacity: 0.72
                                                }

                                                Rectangle {
                                                    anchors.top: parent.top
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.topMargin: 6
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    height: 14
                                                    radius: 5
                                                    color: "#E4140F0C"
                                                    border.width: 1
                                                    border.color: "#44D97757"

                                                    Row {
                                                        x: 6; anchors.verticalCenter: parent.verticalCenter
                                                        spacing: 3
                                                        Rectangle { width: 10; height: 6; radius: 2; color: "#d97757" }
                                                        Rectangle { width: 6; height: 6; radius: 2; color: "#36E8B88A" }
                                                    }
                                                    Rectangle {
                                                        anchors.centerIn: parent
                                                        width: 30; height: 7; radius: 3
                                                        color: "#22E8B88A"
                                                    }
                                                    Rectangle {
                                                        anchors.right: parent.right
                                                        anchors.rightMargin: 6
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 10; height: 6; radius: 2; color: "#d97757"
                                                    }
                                                }

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.topMargin: 26
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    anchors.bottomMargin: 8
                                                    spacing: 6

                                                    Rectangle {
                                                        Layout.fillWidth: true
                                                        Layout.fillHeight: true
                                                        Layout.preferredWidth: 108
                                                        radius: 6
                                                        color: "#CC18120E"
                                                        border.width: 1
                                                        border.color: "#88d97757"

                                                        Rectangle { x: 9; y: 11; width: 40; height: 4; radius: 2; color: "#d97757" }
                                                        Rectangle { x: 9; y: 21; width: 60; height: 3; radius: 1; color: "#38f2e9df" }
                                                        Rectangle { x: 9; y: 29; width: 44; height: 3; radius: 1; color: "#28e8b88a" }
                                                    }

                                                    Rectangle {
                                                        Layout.fillWidth: true
                                                        Layout.fillHeight: true
                                                        Layout.preferredWidth: 64
                                                        radius: 6
                                                        color: "#B8140F0C"
                                                        border.width: 1
                                                        border.color: "#22E8B88A"
                                                    }
                                                }
                                            }

                                            // Theme 7 (Yozakura: night cherry blossom wallpaper + pill-capsule top bar)
                                            Item {
                                                anchors.fill: parent
                                                visible: modelData.style === "yozakura"

                                                Image {
                                                    anchors.fill: parent
                                                    source: "file:///home/mtm/.config/hypr-themes/yozakura/banner.jpg"
                                                    fillMode: Image.PreserveAspectCrop
                                                    asynchronous: true
                                                    opacity: 0.78
                                                }

                                                Rectangle {
                                                    anchors.top: parent.top
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.topMargin: 6
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    height: 14
                                                    radius: 7
                                                    color: "#E40E0B10"
                                                    border.width: 1
                                                    border.color: "#44DFA3B7"

                                                    Row {
                                                        x: 5; anchors.verticalCenter: parent.verticalCenter
                                                        spacing: 3
                                                        Rectangle { width: 8; height: 8; radius: 4; color: "#dfa3b7" }
                                                        Rectangle { width: 10; height: 6; radius: 3; anchors.verticalCenter: parent.verticalCenter; color: "#2ADFA3B7" }
                                                    }
                                                    Rectangle {
                                                        anchors.centerIn: parent
                                                        width: 32; height: 7; radius: 4
                                                        color: "#28DFA3B7"
                                                    }
                                                    Rectangle {
                                                        anchors.right: parent.right
                                                        anchors.rightMargin: 5
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 10; height: 6; radius: 3; color: "#dfa3b7"
                                                    }
                                                }

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.topMargin: 26
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    anchors.bottomMargin: 8
                                                    spacing: 6

                                                    Rectangle {
                                                        Layout.fillWidth: true
                                                        Layout.fillHeight: true
                                                        Layout.preferredWidth: 108
                                                        radius: 8
                                                        color: "#CC141018"
                                                        border.width: 1
                                                        border.color: "#88dfa3b7"

                                                        Rectangle { x: 9; y: 11; width: 42; height: 4; radius: 2; color: "#dfa3b7" }
                                                        Rectangle { x: 9; y: 21; width: 62; height: 3; radius: 1; color: "#38f5eef2" }
                                                        Rectangle { x: 9; y: 29; width: 46; height: 3; radius: 1; color: "#28dfa3b7" }
                                                    }

                                                    Rectangle {
                                                        Layout.fillWidth: true
                                                        Layout.fillHeight: true
                                                        Layout.preferredWidth: 64
                                                        radius: 8
                                                        color: "#B80E0B10"
                                                        border.width: 1
                                                        border.color: "#22DFA3B7"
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
