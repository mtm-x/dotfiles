import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

Item {
    id: lp

    property string themeId: "sumi-ink"
    property color accentColor: "#dc2626"
    property color accentAlt: "#991b1b"
    property color fgOnAccent: "#ffffff"
    property color borderColor: "#1EFFFFFF"
    property int panelRadius: 12

    property bool open: false
    property string mode: "apps" // "apps" | "windows" | "run"
    property string query: ""
    property int selectedIdx: 0
    signal keyboardMoved()

    property var allApps: []
    property var allWindows: []
    property var freqMap: ({})
    property var runHistory: []

    property string wallSource: ""
    property string _wallStamp: ""
    property string _freqBuf: ""
    property string _wallBuf: ""

    readonly property string uiFont: "Inter"
    readonly property string monoFont: "JetBrainsMono Nerd Font"
    readonly property string iconFont: "JetBrainsMono Nerd Font"

    readonly property string effectiveMode: {
        var q = lp.query.trim();
        if (q.startsWith("@")) return "windows";
        if (q.startsWith(">")) return "run";
        return lp.mode;
    }

    readonly property string effectiveQuery: {
        var q = lp.query.trim();
        if (q.startsWith("@") || q.startsWith(">"))
            return q.substring(1).trim();
        return q;
    }

    readonly property string calcResult: {
        var raw = lp.query.trim();
        if (raw === "") return "";
        var explicit = raw.startsWith("=");
        var expr = explicit ? raw.substring(1).trim() : raw;
        if (expr === "") return "";
        if (!explicit && !/[+\-*/%^]/.test(expr)) return "";
        if (!/^[0-9+\-*/().%\s^]+$/.test(expr)) return "";
        if (!/[0-9]/.test(expr)) return "";
        try {
            var val = Function("\"use strict\"; return (" + expr.replace(/\^/g, "**") + ");")();
            if (typeof val !== "number" || !isFinite(val)) return "";
            if (Math.abs(val - Math.round(val)) < 1e-10)
                return String(Math.round(val));
            return String(Number(val.toFixed(6)));
        } catch (e) {
            return "";
        }
    }

    readonly property bool isPureCalc: lp.calcResult !== "" && (lp.query.trim().startsWith("=") || lp.filteredItems.length === 0)

    readonly property var selectedItem: {
        var items = lp.filteredItems;
        if (!items || items.length === 0) return null;
        var idx = Math.max(0, Math.min(lp.selectedIdx, items.length - 1));
        return items[idx];
    }

    readonly property var filteredItems: {
        var m = lp.effectiveMode;
        var q = lp.effectiveQuery.toLowerCase();

        if (m === "windows") {
            var wOut = [];
            for (var wi = 0; wi < lp.allWindows.length; wi++) {
                var w = lp.allWindows[wi];
                if (q === "") {
                    wOut.push(w);
                } else {
                    var ws = lp.scoreText(w.title, q) + lp.scoreText(w.appClass, q) * 0.8;
                    if (ws > 0) wOut.push(Object.assign({ _s: ws }, w));
                }
            }
            if (q !== "") wOut.sort(function(a, b) { return b._s - a._s; });
            return wOut;
        }

        if (m === "run") {
            var rOut = [];
            if (q !== "") {
                rOut.push({
                    kind: "run",
                    id: "__run_cmd__",
                    name: lp.effectiveQuery,
                    subtitle: "Shell command",
                    iconUrl: "",
                    glyph: "󰆍"
                });
            }
            for (var ri = 0; ri < lp.runHistory.length; ri++) {
                var cmd = lp.runHistory[ri];
                if (!cmd || cmd === lp.effectiveQuery) continue;
                if (q === "" || cmd.toLowerCase().indexOf(q) !== -1) {
                    rOut.push({
                        kind: "run",
                        id: "hist:" + cmd,
                        name: cmd,
                        subtitle: "Recent",
                        iconUrl: "",
                        glyph: "󰋚"
                    });
                }
            }
            return rOut;
        }

        var out = [];
        for (var i = 0; i < lp.allApps.length; i++) {
            var a = lp.allApps[i];
            var freq = lp.freqMap[a.id] || 0;
            if (q === "") {
                out.push({
                    kind: "app",
                    id: a.id,
                    name: a.name,
                    subtitle: a.subtitle,
                    iconUrl: a.iconUrl,
                    initial: a.initial,
                    runInTerminal: a.runInTerminal,
                    entry: a.entry,
                    _s: freq * 100
                });
            } else {
                var sName = lp.scoreText(a.name, q);
                var sSub = lp.scoreText(a.subtitle, q) * 0.45;
                var sId = lp.scoreText(a.searchBlob, q) * 0.35;
                var best = Math.max(sName, sSub, sId);
                if (best > 0) {
                    out.push({
                        kind: "app",
                        id: a.id,
                        name: a.name,
                        subtitle: a.subtitle,
                        iconUrl: a.iconUrl,
                        initial: a.initial,
                        runInTerminal: a.runInTerminal,
                        entry: a.entry,
                        _s: best + Math.min(240, freq * 18)
                    });
                }
            }
        }

        out.sort(function(a, b) {
            if (b._s !== a._s) return b._s - a._s;
            return a.name.localeCompare(b.name);
        });
        return out;
    }

    function scoreText(haystack, needle) {
        if (!haystack || !needle) return 0;
        var h = haystack.toLowerCase();
        if (h === needle) return 1200;
        if (h.startsWith(needle)) return 900 - Math.min(80, h.length - needle.length);
        var idx = h.indexOf(needle);
        if (idx !== -1) {
            var prev = idx > 0 ? h.charAt(idx - 1) : " ";
            var boundary = (prev === " " || prev === "-" || prev === "_" || prev === "." || prev === "/");
            return (boundary ? 650 : 420) - Math.min(60, idx * 2);
        }
        var hi = 0, streak = 0, bonus = 0;
        for (var ni = 0; ni < needle.length; ni++) {
            var found = h.indexOf(needle.charAt(ni), hi);
            if (found === -1) return 0;
            if (found === hi) {
                streak++;
                bonus += streak * 10;
            } else {
                streak = 0;
                if (found > 0 && " -_./".indexOf(h.charAt(found - 1)) !== -1)
                    bonus += 14;
            }
            hi = found + 1;
        }
        return 140 + Math.min(180, bonus) - Math.min(60, h.length);
    }

    function toFileUrl(path) {
        if (!path || path === "") return "";
        return "file://" + path.replace(/%/g, "%25").replace(/#/g, "%23").replace(/\?/g, "%3F");
    }

    function resolveAppIcon(iconName, appId, appName) {
        var candidates = [iconName, appId, appName];
        for (var i = 0; i < candidates.length; i++) {
            var c = candidates[i];
            if (!c || c === "") continue;
            if (c.startsWith("/")) return lp.toFileUrl(c);
            if (c.startsWith("file://")) return c;
            var p = Quickshell.iconPath(c, true);
            if (p && p !== "") return p;
            var low = c.toLowerCase();
            if (low !== c) {
                var p2 = Quickshell.iconPath(low, true);
                if (p2 && p2 !== "") return p2;
            }
        }
        return "";
    }

    function rebuildApps() {
        var raw = DesktopEntries.applications ? DesktopEntries.applications.values : [];
        var list = [];
        var seen = ({});
        for (var i = 0; i < raw.length; i++) {
            var e = raw[i];
            if (!e || !e.name || e.noDisplay) continue;
            var id = e.id || e.name;
            if (seen[id]) continue;
            seen[id] = true;
            var sub = (e.genericName && e.genericName !== e.name) ? e.genericName : (e.comment || "");
            var kw = "";
            if (e.keywords && e.keywords.length) {
                try { kw = e.keywords.join(" "); } catch (err) { kw = ""; }
            }
            var cats = "";
            if (e.categories && e.categories.length) {
                try { cats = e.categories.join(" "); } catch (err2) { cats = ""; }
            }
            list.push({
                id: id,
                name: e.name,
                subtitle: sub,
                iconUrl: lp.resolveAppIcon(e.icon, e.id, e.name),
                initial: e.name.trim().charAt(0).toUpperCase() || "A",
                runInTerminal: !!e.runInTerminal,
                searchBlob: (id + " " + kw + " " + cats).toLowerCase(),
                entry: e
            });
        }
        lp.allApps = list;
    }

    function rebuildWindows() {
        Hyprland.refreshToplevels();
        var toplevels = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        var list = [];
        for (var i = 0; i < toplevels.length; i++) {
            var t = toplevels[i];
            if (!t || !t.workspace || t.workspace.id <= 0) continue;
            var ipc = t.lastIpcObject || {};
            var appClass = ipc.class || ipc.initialClass || (t.wayland ? (t.wayland.appId || "") : "");
            var iconClass = /^(kitty-ws-.+|kitty-session.*|floating-kitty|cliamp-scratchpad|bluetui-window|nmtui-window|tty-clock-window)$/i.test(appClass) ? "kitty" : appClass;
            var entry = iconClass ? DesktopEntries.heuristicLookup(iconClass) : null;
            var iconUrl = "";
            if (entry && entry.icon) iconUrl = Quickshell.iconPath(entry.icon, true);
            if (!iconUrl && iconClass) iconUrl = Quickshell.iconPath(iconClass.toLowerCase(), true);
            var title = t.title || appClass || "Window";
            list.push({
                kind: "window",
                id: t.address,
                address: t.address,
                name: title,
                subtitle: (appClass || "Window") + " · WS " + (t.workspace.name || t.workspace.id),
                appClass: appClass,
                wsName: (t.workspace.id < 10 ? "0" : "") + (t.workspace.name || String(t.workspace.id)),
                iconUrl: iconUrl,
                initial: (appClass || title).trim().charAt(0).toUpperCase() || "W",
                focusHistoryID: (ipc.focusHistoryID !== undefined) ? ipc.focusHistoryID : 999
            });
        }
        list.sort(function(a, b) {
            if (a.focusHistoryID !== b.focusHistoryID)
                return a.focusHistoryID - b.focusHistoryID;
            return a.wsName.localeCompare(b.wsName);
        });
        lp.allWindows = list;
    }

    function syncWall() {
        lp._wallBuf = "";
        wallSyncProc.running = false;
        wallSyncProc.running = true;
    }

    function loadFreq() {
        lp._freqBuf = "";
        freqReadProc.running = false;
        freqReadProc.running = true;
    }

    function saveFreq() {
        var payload = JSON.stringify({ freq: lp.freqMap, run: lp.runHistory.slice(0, 20) });
        freqWriteProc.running = false;
        freqWriteProc.command = [
            "sh", "-c",
            "mkdir -p \"$HOME/.config/hypr-themes\" && printf '%s' \"$1\" > \"$HOME/.config/hypr-themes/launcher_freq.json\"",
            "sh", payload
        ];
        freqWriteProc.running = true;
    }

    function bumpFreq(appId) {
        if (!appId) return;
        var next = Object.assign({}, lp.freqMap);
        next[appId] = (next[appId] || 0) + 1;
        lp.freqMap = next;
        lp.saveFreq();
    }

    function recordRun(cmd) {
        var next = [cmd];
        for (var i = 0; i < lp.runHistory.length && next.length < 20; i++) {
            if (lp.runHistory[i] !== cmd) next.push(lp.runHistory[i]);
        }
        lp.runHistory = next;
        lp.saveFreq();
    }

    function toggle(initialMode) {
        if (lp.open) {
            if (initialMode && initialMode !== "" && initialMode !== lp.mode) {
                lp.mode = initialMode;
                lp.selectedIdx = 0;
                if (initialMode === "windows") lp.rebuildWindows();
                return;
            }
            lp.close();
            return;
        }
        lp.mode = (initialMode && initialMode !== "") ? initialMode : "apps";
        lp.query = "";
        lp.selectedIdx = 0;
        lp.rebuildApps();
        lp.rebuildWindows();
        lp.syncWall();
        lp.open = true;
    }

    function close() {
        lp.open = false;
    }

    function cycleMode(dir) {
        var order = ["apps", "windows", "run"];
        var idx = order.indexOf(lp.mode);
        if (idx < 0) idx = 0;
        lp.mode = order[(idx + dir + order.length) % order.length];
        lp.selectedIdx = 0;
        if (lp.mode === "windows") lp.rebuildWindows();
    }

    function setMode(m) {
        if (lp.query.startsWith("@") || lp.query.startsWith(">"))
            lp.query = lp.effectiveQuery;
        lp.mode = m;
        lp.selectedIdx = 0;
        if (m === "windows") lp.rebuildWindows();
    }

    function copyCalc() {
        if (lp.calcResult === "") return;
        execProc.running = false;
        execProc.command = ["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", lp.calcResult];
        execProc.running = true;
        lp.close();
    }

    function activateItem(item, inTerminal) {
        if (!item) return;
        lp.close();

        if (item.kind === "app") {
            lp.bumpFreq(item.id);
            var e = item.entry;
            if (!e) return;
            try {
                if (item.runInTerminal || inTerminal) {
                    var cmdList = e.command && e.command.length > 0 ? e.command : [];
                    if (cmdList.length > 0) {
                        Quickshell.execDetached({
                            command: ["kitty", "-e"].concat(cmdList),
                            workingDirectory: e.workingDirectory || ""
                        });
                    } else {
                        e.execute();
                    }
                } else {
                    e.execute();
                }
            } catch (err) {}
            return;
        }

        if (item.kind === "window" && item.address) {
            var addr = item.address.startsWith("0x") ? item.address : ("0x" + item.address);
            execProc.running = false;
            execProc.command = ["hyprctl", "dispatch", "focuswindow", "address:" + addr];
            execProc.running = true;
            return;
        }

        if (item.kind === "run" && item.name) {
            lp.recordRun(item.name);
            if (inTerminal) {
                Quickshell.execDetached(["kitty", "-e", "sh", "-c", item.name + "; echo ''; read -n 1 -s -r -p 'Press any key to close...'"]);
            } else {
                Quickshell.execDetached(["sh", "-c", item.name]);
            }
        }
    }

    function activateSelected(inTerminal) {
        if (lp.isPureCalc) {
            lp.copyCalc();
            return;
        }
        var items = lp.filteredItems;
        if (items.length === 0) return;
        var idx = Math.max(0, Math.min(lp.selectedIdx, items.length - 1));
        lp.activateItem(items[idx], inTerminal);
    }

    function handleKey(ev, input, cols) {
        var n = lp.filteredItems.length;
        if (ev.key === Qt.Key_Escape) {
            if (input.text !== "") input.text = "";
            else lp.close();
            ev.accepted = true;
        } else if (ev.key === Qt.Key_Tab) {
            lp.cycleMode(1);
            ev.accepted = true;
        } else if (ev.key === Qt.Key_Backtab) {
            lp.cycleMode(-1);
            ev.accepted = true;
        } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
            lp.activateSelected(!!(ev.modifiers & Qt.ShiftModifier));
            ev.accepted = true;
        } else if (ev.key === Qt.Key_Down || ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_J)) {
            if (n > 0) { lp.selectedIdx = (lp.selectedIdx + cols < n) ? (lp.selectedIdx + cols) : (lp.selectedIdx % cols); lp.keyboardMoved(); }
            ev.accepted = true;
        } else if (ev.key === Qt.Key_Up || ((ev.modifiers & Qt.ControlModifier) && ev.key === Qt.Key_K)) {
            if (n > 0) { lp.selectedIdx = (lp.selectedIdx - cols >= 0) ? (lp.selectedIdx - cols) : (n - 1); lp.keyboardMoved(); }
            ev.accepted = true;
        } else if (cols > 1 && ev.key === Qt.Key_Right && input.text === "") {
            if (n > 0) { lp.selectedIdx = (lp.selectedIdx + 1) % n; lp.keyboardMoved(); }
            ev.accepted = true;
        } else if (cols > 1 && ev.key === Qt.Key_Left && input.text === "") {
            if (n > 0) { lp.selectedIdx = (lp.selectedIdx - 1 + n) % n; lp.keyboardMoved(); }
            ev.accepted = true;
        }
    }

    onFilteredItemsChanged: {
        if (lp.selectedIdx >= lp.filteredItems.length)
            lp.selectedIdx = Math.max(0, lp.filteredItems.length - 1);
    }

    Component.onCompleted: {
        lp.loadFreq();
        lp.syncWall();
    }

    Process {
        id: wallSyncProc
        running: false
        command: [
            "sh", "-c",
            "W=$(readlink -f \"$HOME/.config/hypr/current_wallpaper\" 2>/dev/null || true); " +
            "B=\"$HOME/.config/hypr-themes/launcher_banner.jpg\"; " +
            "if [ -n \"$W\" ] && [ -f \"$W\" ]; then " +
            "  WT=$(stat -c %Y \"$W\" 2>/dev/null || echo 0); " +
            "  BT=$(stat -c %Y \"$B\" 2>/dev/null || echo 0); " +
            "  LT=$(stat -c %Y \"$HOME/.config/hypr/current_wallpaper\" 2>/dev/null || echo 0); " +
            "  [ \"$LT\" -gt \"$WT\" ] && WT=\"$LT\"; " +
            "  if [ -f \"$B\" ] && [ -s \"$B\" ] && [ \"$BT\" -ge \"$WT\" ]; then " +
            "    printf '%s|%s\\n' \"$B\" \"$BT:$W\"; " +
            "  else " +
            "    printf '%s|%s\\n' \"$W\" \"$WT:$W\"; " +
            "    if command -v vipsthumbnail >/dev/null 2>&1; then " +
            "      TMP=\"${B%.jpg}.tmp.jpg\"; " +
            "      (vipsthumbnail \"$W\" --size 960x540 -o \"${TMP}[Q=84,strip]\" >/dev/null 2>&1 && mv -f \"$TMP\" \"$B\") & " +
            "    fi; " +
            "  fi; " +
            "elif [ -f \"$B\" ]; then " +
            "  printf '%s|%s\\n' \"$B\" \"$(stat -c %Y \"$B\" 2>/dev/null || echo 1)\"; " +
            "fi"
        ]
        stdout: SplitParser {
            onRead: function(line) { lp._wallBuf = line.trim(); }
        }
        onExited: {
            if (!lp._wallBuf) return;
            var parts = lp._wallBuf.split("|");
            var path = parts[0] || "";
            var stamp = parts.slice(1).join("|") || path;
            if (!path) return;
            var url = lp.toFileUrl(path);
            if (stamp !== lp._wallStamp || url !== lp.wallSource) {
                lp._wallStamp = stamp;
                if (lp.wallSource === url) {
                    lp.wallSource = "";
                    Qt.callLater(function() { lp.wallSource = url; });
                } else {
                    lp.wallSource = url;
                }
            }
        }
    }

    Process {
        id: freqReadProc
        running: false
        command: ["sh", "-c", "cat \"$HOME/.config/hypr-themes/launcher_freq.json\" 2>/dev/null || true"]
        stdout: SplitParser {
            splitMarker: ""
            onRead: function(chunk) { lp._freqBuf += chunk; }
        }
        onExited: {
            if (!lp._freqBuf || lp._freqBuf.trim() === "") return;
            try {
                var obj = JSON.parse(lp._freqBuf);
                if (obj && obj.freq) lp.freqMap = obj.freq;
                if (obj && Array.isArray(obj.run)) lp.runHistory = obj.run;
            } catch (e) {}
        }
    }

    Process { id: freqWriteProc; running: false }
    Process { id: execProc; running: false }

    // =====================================================================
    // 7 DEAD-CENTER THEME LAUNCHERS (LazyLoaded = 0 KB idle RAM)
    // =====================================================================
    LazyLoader {
        active: lp.open

        PanelWindow {
            id: launchWin

            property bool _focusReleased: false
            WlrLayershell.namespace: "quickshell-launcher"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: launchWin._focusReleased ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            Timer {
                interval: 60
                running: true
                onTriggered: launchWin._focusReleased = true
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Rectangle {
                id: scrim
                anchors.fill: parent
                color: "#52000000"
                opacity: 0

                Component.onCompleted: opacity = 1
                Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                MouseArea {
                    anchors.fill: parent
                    onClicked: lp.close()
                }

                Component {
                    id: wallArtComp

                    Image {
                        anchors.fill: parent
                        source: lp.wallSource
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        smooth: true
                        mipmap: true
                        sourceSize: Qt.size(960, 540)
                        opacity: status === Image.Ready ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 150 } }
                    }
                }

                Loader {
                    id: viewLoader
                    anchors.fill: parent
                    sourceComponent: {
                        if (lp.themeId === "monolith") return monolithView;
                        if (lp.themeId === "kintsugi") return kintsugiView;
                        if (lp.themeId === "nordic") return nordicView;
                        if (lp.themeId === "matcha") return matchaView;
                        if (lp.themeId === "terracotta") return terracottaView;
                        if (lp.themeId === "yozakura") return yozakuraView;
                        return sumiView;
                    }
                }

                // =========================================================
                // 01. SUMI-INK — Centered Left-Poster Editorial Split
                // =========================================================
                Component {
                    id: sumiView

                    Item {
                        anchors.fill: parent

                        Rectangle {
                            id: sumiCard
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 80, 810)
                            height: Math.min(parent.height - 100, 480)
                            radius: 5
                            color: "#F408080B"
                            border.width: 1
                            border.color: "#22FFFFFF"
                            clip: true
                            scale: 0.97
                            opacity: 0

                            Component.onCompleted: {
                                scale = 1.0;
                                opacity = 1.0;
                                sumiInput.forceActiveFocus();
                            }
                            Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 110 } }

                            MouseArea { anchors.fill: parent }

                            RowLayout {
                                anchors.fill: parent
                                spacing: 0

                                // Left vertical live-wallpaper artwork column
                                Item {
                                    Layout.preferredWidth: 296
                                    Layout.fillHeight: true
                                    clip: true

                                    Rectangle { anchors.fill: parent; color: "#0D0D11" }
                                    Loader { anchors.fill: parent; sourceComponent: wallArtComp }

                                    Rectangle {
                                        anchors.fill: parent
                                        gradient: Gradient {
                                            orientation: Gradient.Vertical
                                            GradientStop { position: 0.0; color: "#1808080B" }
                                            GradientStop { position: 0.65; color: "#4808080B" }
                                            GradientStop { position: 1.0; color: "#E608080B" }
                                        }
                                    }

                                    // Clean mode tabs along bottom of poster
                                    Row {
                                        anchors.left: parent.left
                                        anchors.bottom: parent.bottom
                                        anchors.margins: 18
                                        spacing: 16

                                        Repeater {
                                            model: [
                                                { id: "apps", label: "APPS" },
                                                { id: "windows", label: "WIN" },
                                                { id: "run", label: "RUN" }
                                            ]
                                            delegate: Text {
                                                readonly property bool act: lp.effectiveMode === modelData.id
                                                text: modelData.label
                                                color: act ? "#ffffff" : "#8b8682"
                                                font.family: lp.monoFont
                                                font.pixelSize: 10
                                                font.weight: act ? Font.DemiBold : Font.Normal
                                                font.letterSpacing: 1.4

                                                Rectangle {
                                                    visible: parent.act
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.bottom: parent.bottom
                                                    anchors.bottomMargin: -4
                                                    height: 2
                                                    color: "#dc2626"
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    anchors.margins: -5
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: { lp.setMode(modelData.id); sumiInput.forceActiveFocus(); }
                                                }
                                            }
                                        }
                                    }

                                    Rectangle {
                                        anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.right: parent.right
                                        width: 1; color: "#1EFFFFFF"
                                    }
                                }

                                // Right pane: razor search + numbered list
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 0

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 54
                                        color: "#FF0E0E12"

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 20
                                            anchors.rightMargin: 20
                                            spacing: 12

                                            Text {
                                                text: "墨"
                                                color: "#dc2626"
                                                font.family: "Noto Sans CJK JP"
                                                font.pixelSize: 15
                                                font.weight: Font.Bold
                                            }

                                            TextInput {
                                                id: sumiInput
                                                Layout.fillWidth: true
                                                color: "#ece7df"
                                                selectionColor: "#dc2626"
                                                selectedTextColor: "#ffffff"
                                                font.family: lp.uiFont
                                                font.pixelSize: 14
                                                clip: true
                                                selectByMouse: true
                                                Component.onCompleted: text = lp.query
                                                Connections {
                                                    target: lp
                                                    function onQueryChanged() { if (sumiInput.text !== lp.query) sumiInput.text = lp.query; }
                                                }
                                                onTextChanged: if (lp.query !== text) { lp.query = text; lp.selectedIdx = 0; }
                                                Keys.onPressed: function(ev) { lp.handleKey(ev, sumiInput, 1); }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: sumiInput.text === ""
                                                    text: "Search..."
                                                    color: "#575350"
                                                    font.family: lp.uiFont
                                                    font.pixelSize: 14
                                                }
                                            }

                                            Text {
                                                visible: lp.calcResult !== ""
                                                text: "= " + lp.calcResult
                                                color: "#dc2626"
                                                font.family: lp.monoFont
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: lp.copyCalc() }
                                            }
                                        }

                                        Rectangle {
                                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                            height: 2; color: "#dc2626"
                                        }
                                    }

                                    ListView {
                                        id: sumiList
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        model: lp.filteredItems
                                        currentIndex: lp.selectedIdx
                                        clip: true
                                        topMargin: 8
                                        bottomMargin: 8
                                        boundsBehavior: Flickable.StopAtBounds

                                        Connections {
                                            target: lp
                                            function onKeyboardMoved() {
                                                if (lp.selectedIdx >= 0) sumiList.positionViewAtIndex(lp.selectedIdx, ListView.Contain);
                                            }
                                        }
                                        SlimScrollBar { target: sumiList }

                                        delegate: Rectangle {
                                            readonly property bool isSel: index === lp.selectedIdx
                                            width: sumiList.width
                                            height: 44
                                            color: isSel ? "#1ADC2626" : (sMa.containsMouse ? "#0BFFFFFF" : "transparent")

                                            Rectangle {
                                                visible: isSel
                                                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                                width: 3; color: "#dc2626"
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 20
                                                anchors.rightMargin: 20
                                                spacing: 12

                                                Text {
                                                    text: (index < 9 ? "0" : "") + (index + 1)
                                                    color: isSel ? "#dc2626" : "#423e3c"
                                                    font.family: lp.monoFont
                                                    font.pixelSize: 10
                                                    Layout.preferredWidth: 18
                                                }

                                                Item {
                                                    Layout.preferredWidth: 24; Layout.preferredHeight: 24
                                                    IconImage {
                                                        anchors.centerIn: parent
                                                        visible: modelData.iconUrl !== ""
                                                        source: modelData.iconUrl
                                                        implicitSize: 22
                                                        mipmap: true
                                                    }
                                                    Text {
                                                        anchors.centerIn: parent
                                                        visible: modelData.iconUrl === ""
                                                        text: modelData.glyph || modelData.initial || "A"
                                                        color: isSel ? "#ece7df" : "#7a7572"
                                                        font.family: modelData.glyph ? lp.iconFont : lp.uiFont
                                                        font.pixelSize: 13
                                                        font.weight: Font.DemiBold
                                                    }
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.name || ""
                                                    color: isSel ? "#ffffff" : "#d4cfc7"
                                                    font.family: lp.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: isSel ? Font.DemiBold : Font.Normal
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    visible: modelData.kind === "window" && !!(modelData.wsName)
                                                    text: modelData.wsName || ""
                                                    color: isSel ? "#dc2626" : "#5e5a57"
                                                    font.family: lp.monoFont
                                                    font.pixelSize: 10
                                                    font.weight: Font.DemiBold
                                                }
                                            }

                                            MouseArea {
                                                id: sMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onEntered: lp.selectedIdx = index
                                                onClicked: function(ev) { lp.activateItem(modelData, !!(ev.modifiers & Qt.ShiftModifier)); }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // =========================================================
                // 02. MONOLITH — Centered Detached Spotlight Pill + Glass Sheet
                // =========================================================
                Component {
                    id: monolithView

                    Item {
                        anchors.fill: parent

                        Column {
                            id: monoStack
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 80, 660)
                            spacing: 10
                            scale: 0.97
                            opacity: 0

                            Component.onCompleted: {
                                scale = 1.0;
                                opacity = 1.0;
                                monoInput.forceActiveFocus();
                            }
                            Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 110 } }

                            // Island 1: Floating Search Pill
                            Rectangle {
                                width: parent.width
                                height: 52
                                radius: 26
                                color: "#F00B0B0E"
                                border.width: 1
                                border.color: "#2CFFFFFF"

                                MouseArea { anchors.fill: parent }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 22
                                    anchors.rightMargin: 18
                                    spacing: 12

                                    Text {
                                        text: "󰍉"
                                        color: "#f4f1ea"
                                        font.family: lp.iconFont
                                        font.pixelSize: 16
                                    }

                                    TextInput {
                                        id: monoInput
                                        Layout.fillWidth: true
                                        color: "#f4f1ea"
                                        selectionColor: "#f4f1ea"
                                        selectedTextColor: "#09090b"
                                        font.family: lp.uiFont
                                        font.pixelSize: 15
                                        clip: true
                                        selectByMouse: true
                                        Component.onCompleted: text = lp.query
                                        Connections {
                                            target: lp
                                            function onQueryChanged() { if (monoInput.text !== lp.query) monoInput.text = lp.query; }
                                        }
                                        onTextChanged: if (lp.query !== text) { lp.query = text; lp.selectedIdx = 0; }
                                        Keys.onPressed: function(ev) { lp.handleKey(ev, monoInput, 2); }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: monoInput.text === ""
                                            text: "Search..."
                                            color: "#5f5d58"
                                            font.family: lp.uiFont
                                            font.pixelSize: 15
                                        }
                                    }

                                    Rectangle {
                                        visible: lp.calcResult !== ""
                                        Layout.preferredHeight: 26
                                        Layout.preferredWidth: mCalcTxt.implicitWidth + 16
                                        radius: 13
                                        color: "#f4f1ea"
                                        Text {
                                            id: mCalcTxt
                                            anchors.centerIn: parent
                                            text: "= " + lp.calcResult
                                            color: "#09090b"
                                            font.family: lp.monoFont
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: lp.copyCalc() }
                                    }

                                    Row {
                                        spacing: 4
                                        Repeater {
                                            model: ["apps", "windows", "run"]
                                            delegate: Rectangle {
                                                readonly property bool act: lp.effectiveMode === modelData
                                                width: act ? 18 : 6
                                                height: 6
                                                radius: 3
                                                color: act ? "#f4f1ea" : "#3AFFFFFF"
                                                Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                                                MouseArea {
                                                    anchors.fill: parent
                                                    anchors.margins: -4
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: { lp.setMode(modelData); monoInput.forceActiveFocus(); }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Island 2: Detached Glass Sheet with Ambient Wallpaper Bleed
                            Rectangle {
                                width: parent.width
                                height: Math.min(launchWin.screen.height - 180, 424)
                                radius: 20
                                color: "#EC0A0A0D"
                                border.width: 1
                                border.color: "#1FFFFFFF"
                                clip: true

                                MouseArea { anchors.fill: parent }

                                Item {
                                    anchors.fill: parent
                                    opacity: 0.16
                                    Loader { anchors.fill: parent; sourceComponent: wallArtComp }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    gradient: Gradient {
                                        orientation: Gradient.Vertical
                                        GradientStop { position: 0.0; color: "#780A0A0D" }
                                        GradientStop { position: 1.0; color: "#E80A0A0D" }
                                    }
                                }

                                GridView {
                                    id: monoGrid
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    model: lp.filteredItems
                                    currentIndex: lp.selectedIdx
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds
                                    cellWidth: Math.max(160, Math.floor((width - 10) / 2))
                                    cellHeight: 54

                                    Connections {
                                        target: lp
                                        function onKeyboardMoved() {
                                            if (lp.selectedIdx >= 0) monoGrid.positionViewAtIndex(lp.selectedIdx, GridView.Contain);
                                        }
                                    }
                                    SlimScrollBar { target: monoGrid }

                                    delegate: Item {
                                        width: monoGrid.cellWidth
                                        height: monoGrid.cellHeight
                                        readonly property bool isSel: index === lp.selectedIdx

                                        Rectangle {
                                            anchors.fill: parent
                                            anchors.margins: 4
                                            radius: 13
                                            color: isSel ? "#f4f1ea" : (mgMa.containsMouse ? "#14FFFFFF" : "transparent")
                                            Behavior on color { ColorAnimation { duration: 90 } }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 12
                                                anchors.rightMargin: 12
                                                spacing: 11

                                                Item {
                                                    Layout.preferredWidth: 26; Layout.preferredHeight: 26
                                                    IconImage {
                                                        anchors.centerIn: parent
                                                        visible: modelData.iconUrl !== ""
                                                        source: modelData.iconUrl
                                                        implicitSize: 24
                                                        mipmap: true
                                                    }
                                                    Text {
                                                        anchors.centerIn: parent
                                                        visible: modelData.iconUrl === ""
                                                        text: modelData.glyph || modelData.initial || "A"
                                                        color: isSel ? "#09090b" : "#b6b2aa"
                                                        font.family: modelData.glyph ? lp.iconFont : lp.uiFont
                                                        font.pixelSize: 13
                                                        font.weight: Font.DemiBold
                                                    }
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.name || ""
                                                    color: isSel ? "#09090b" : "#e5e2db"
                                                    font.family: lp.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: isSel ? Font.DemiBold : Font.Normal
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            MouseArea {
                                                id: mgMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onEntered: lp.selectedIdx = index
                                                onClicked: function(ev) { lp.activateItem(modelData, !!(ev.modifiers & Qt.ShiftModifier)); }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // =========================================================
                // 03. VELVET INDIGO (kintsugi) — Centered Sculpted Indigo + Right Rounded Art
                // =========================================================
                Component {
                    id: kintsugiView

                    Item {
                        anchors.fill: parent

                        Rectangle {
                            id: kinCard
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 80, 820)
                            height: Math.min(parent.height - 100, 488)
                            radius: 18
                            color: "#F20B0B0F"
                            border.width: 1
                            border.color: "#289A8EC2"
                            clip: true
                            scale: 0.97
                            opacity: 0

                            Component.onCompleted: {
                                scale = 1.0;
                                opacity = 1.0;
                                kinInput.forceActiveFocus();
                            }
                            Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 110 } }

                            MouseArea { anchors.fill: parent }

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 16
                                spacing: 16

                                // Left pane: Sculpted search pill + 2-column lavender grid
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 12

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 46
                                        radius: 13
                                        color: "#FF14141C"
                                        border.width: 1
                                        border.color: kinInput.activeFocus ? "#9a8ec2" : "#229A8EC2"

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 14
                                            anchors.rightMargin: 12
                                            spacing: 10

                                            Rectangle {
                                                Layout.preferredWidth: 26
                                                Layout.preferredHeight: 26
                                                radius: 8
                                                color: "#1E9A8EC2"

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "紫"
                                                    color: "#c0b8d8"
                                                    font.family: "Noto Sans CJK JP"
                                                    font.pixelSize: 13
                                                    font.weight: Font.Bold
                                                }
                                            }

                                            TextInput {
                                                id: kinInput
                                                Layout.fillWidth: true
                                                color: "#ebe9f2"
                                                selectionColor: "#9a8ec2"
                                                selectedTextColor: "#0b0b0f"
                                                font.family: lp.uiFont
                                                font.pixelSize: 14
                                                clip: true
                                                selectByMouse: true
                                                Component.onCompleted: text = lp.query
                                                Connections {
                                                    target: lp
                                                    function onQueryChanged() { if (kinInput.text !== lp.query) kinInput.text = lp.query; }
                                                }
                                                onTextChanged: if (lp.query !== text) { lp.query = text; lp.selectedIdx = 0; }
                                                Keys.onPressed: function(ev) { lp.handleKey(ev, kinInput, 2); }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: kinInput.text === ""
                                                    text: "Search..."
                                                    color: "#6b6878"
                                                    font.family: lp.uiFont
                                                    font.pixelSize: 14
                                                }
                                            }

                                            Text {
                                                visible: lp.calcResult !== ""
                                                text: "= " + lp.calcResult
                                                color: "#c0b8d8"
                                                font.family: lp.monoFont
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: lp.copyCalc() }
                                            }
                                        }
                                    }

                                    GridView {
                                        id: kinGrid
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        model: lp.filteredItems
                                        currentIndex: lp.selectedIdx
                                        clip: true
                                        boundsBehavior: Flickable.StopAtBounds
                                        cellWidth: Math.max(160, Math.floor((width - 10) / 2))
                                        cellHeight: 54

                                        Connections {
                                            target: lp
                                            function onKeyboardMoved() {
                                                if (lp.selectedIdx >= 0) kinGrid.positionViewAtIndex(lp.selectedIdx, GridView.Contain);
                                            }
                                        }
                                        SlimScrollBar { target: kinGrid }

                                        delegate: Item {
                                            width: kinGrid.cellWidth
                                            height: kinGrid.cellHeight
                                            readonly property bool isSel: index === lp.selectedIdx

                                            Rectangle {
                                                anchors.fill: parent
                                                anchors.margins: 4
                                                radius: 12
                                                color: isSel ? "#9a8ec2" : (kMa.containsMouse ? "#189A8EC2" : "#FF13131A")
                                                border.width: 1
                                                border.color: isSel ? "#c0b8d8" : "#149A8EC2"
                                                Behavior on color { ColorAnimation { duration: 100 } }

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 12
                                                    anchors.rightMargin: 12
                                                    spacing: 10

                                                    Item {
                                                        Layout.preferredWidth: 26; Layout.preferredHeight: 26
                                                        IconImage {
                                                            anchors.centerIn: parent
                                                            visible: modelData.iconUrl !== ""
                                                            source: modelData.iconUrl
                                                            implicitSize: 24
                                                            mipmap: true
                                                        }
                                                        Text {
                                                            anchors.centerIn: parent
                                                            visible: modelData.iconUrl === ""
                                                            text: modelData.glyph || modelData.initial || "A"
                                                            color: isSel ? "#0b0b0f" : "#c0b8d8"
                                                            font.family: modelData.glyph ? lp.iconFont : lp.uiFont
                                                            font.pixelSize: 13
                                                            font.weight: Font.DemiBold
                                                        }
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.name || ""
                                                        color: isSel ? "#0b0b0f" : "#dfdce8"
                                                        font.family: lp.uiFont
                                                        font.pixelSize: 13
                                                        font.weight: isSel ? Font.DemiBold : Font.Normal
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                MouseArea {
                                                    id: kMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onEntered: lp.selectedIdx = index
                                                    onClicked: function(ev) { lp.activateItem(modelData, !!(ev.modifiers & Qt.ShiftModifier)); }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Right pane: Rounded live wallpaper portrait + soft mode pills
                                Rectangle {
                                    Layout.preferredWidth: 240
                                    Layout.fillHeight: true
                                    radius: 14
                                    color: "#14141C"
                                    border.width: 1
                                    border.color: "#289A8EC2"
                                    clip: true

                                    Loader { anchors.fill: parent; sourceComponent: wallArtComp }

                                    Rectangle {
                                        anchors.fill: parent
                                        gradient: Gradient {
                                            orientation: Gradient.Vertical
                                            GradientStop { position: 0.0; color: "#140B0B0F" }
                                            GradientStop { position: 0.65; color: "#480B0B0F" }
                                            GradientStop { position: 1.0; color: "#E60B0B0F" }
                                        }
                                    }

                                    Row {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 14
                                        spacing: 6

                                        Repeater {
                                            model: [
                                                { id: "apps", label: "Apps" },
                                                { id: "windows", label: "Win" },
                                                { id: "run", label: "Run" }
                                            ]
                                            delegate: Rectangle {
                                                readonly property bool act: lp.effectiveMode === modelData.id
                                                height: 26
                                                width: kModeLbl.implicitWidth + 18
                                                radius: 13
                                                color: act ? "#9a8ec2" : "#B8111118"
                                                border.width: 1
                                                border.color: act ? "#c0b8d8" : "#269A8EC2"

                                                Text {
                                                    id: kModeLbl
                                                    anchors.centerIn: parent
                                                    text: modelData.label
                                                    color: act ? "#0b0b0f" : "#c8c2dc"
                                                    font.family: lp.uiFont
                                                    font.pixelSize: 11
                                                    font.weight: act ? Font.DemiBold : Font.Medium
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: { lp.setMode(modelData.id); kinInput.forceActiveFocus(); }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // =========================================================
                // 04. NORDIC — Centered Frosted Minimal Spotlight
                // =========================================================
                Component {
                    id: nordicView

                    Item {
                        anchors.fill: parent

                        Rectangle {
                            id: nordCard
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 80, 580)
                            height: Math.min(parent.height - 100, 500)
                            radius: 16
                            color: "#EE0F131A"
                            border.width: 1
                            border.color: "#30A8C7E0"
                            clip: true
                            scale: 0.97
                            opacity: 0

                            Component.onCompleted: {
                                scale = 1.0;
                                opacity = 1.0;
                                nordInput.forceActiveFocus();
                            }
                            Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 110 } }

                            MouseArea { anchors.fill: parent }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 16
                                spacing: 12

                                // Clean inset panoramic wallpaper strip
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 108
                                    radius: 11
                                    color: "#171E29"
                                    border.width: 1
                                    border.color: "#28A8C7E0"
                                    clip: true

                                    Loader { anchors.fill: parent; sourceComponent: wallArtComp }

                                    Rectangle {
                                        anchors.fill: parent
                                        gradient: Gradient {
                                            orientation: Gradient.Vertical
                                            GradientStop { position: 0.0; color: "#140F131A" }
                                            GradientStop { position: 1.0; color: "#880F131A" }
                                        }
                                    }
                                }

                                // Frosted search bar
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 44
                                    radius: 10
                                    color: "#FF171E29"
                                    border.width: 1
                                    border.color: nordInput.activeFocus ? "#7aa2c4" : "#24A8C7E0"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 14
                                        spacing: 10

                                        Text {
                                            text: "霜"
                                            color: "#7aa2c4"
                                            font.family: "Noto Sans CJK JP"
                                            font.pixelSize: 14
                                        }

                                        TextInput {
                                            id: nordInput
                                            Layout.fillWidth: true
                                            color: "#e5ecf4"
                                            selectionColor: "#7aa2c4"
                                            selectedTextColor: "#0f131a"
                                            font.family: lp.uiFont
                                            font.pixelSize: 14
                                            clip: true
                                            selectByMouse: true
                                            Component.onCompleted: text = lp.query
                                            Connections {
                                                target: lp
                                                function onQueryChanged() { if (nordInput.text !== lp.query) nordInput.text = lp.query; }
                                            }
                                            onTextChanged: if (lp.query !== text) { lp.query = text; lp.selectedIdx = 0; }
                                            Keys.onPressed: function(ev) { lp.handleKey(ev, nordInput, 1); }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: nordInput.text === ""
                                                text: "Search apps..."
                                                color: "#5f7286"
                                                font.family: lp.uiFont
                                                font.pixelSize: 14
                                            }
                                        }

                                        Text {
                                            visible: lp.calcResult !== ""
                                            text: "= " + lp.calcResult
                                            color: "#a8c7e0"
                                            font.family: lp.monoFont
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: lp.copyCalc() }
                                        }
                                    }
                                }

                                // Crisp single-column glacial list
                                ListView {
                                    id: nordList
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    model: lp.filteredItems
                                    currentIndex: lp.selectedIdx
                                    spacing: 4
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds

                                    Connections {
                                        target: lp
                                        function onKeyboardMoved() {
                                            if (lp.selectedIdx >= 0) nordList.positionViewAtIndex(lp.selectedIdx, ListView.Contain);
                                        }
                                    }
                                    SlimScrollBar { target: nordList }

                                    delegate: Rectangle {
                                        readonly property bool isSel: index === lp.selectedIdx
                                        width: nordList.width - (nordList.contentHeight > nordList.height + 1 ? 10 : 0)
                                        height: 44
                                        radius: 10
                                        color: isSel ? "#7aa2c4" : (nMa.containsMouse ? "#12A8C7E0" : "transparent")
                                        Behavior on color { ColorAnimation { duration: 90 } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 13
                                            anchors.rightMargin: 13
                                            spacing: 12

                                            Item {
                                                Layout.preferredWidth: 24; Layout.preferredHeight: 24
                                                IconImage {
                                                    anchors.centerIn: parent
                                                    visible: modelData.iconUrl !== ""
                                                    source: modelData.iconUrl
                                                    implicitSize: 22
                                                    mipmap: true
                                                }
                                                Text {
                                                    anchors.centerIn: parent
                                                    visible: modelData.iconUrl === ""
                                                    text: modelData.glyph || modelData.initial || "A"
                                                    color: isSel ? "#0f131a" : "#7aa2c4"
                                                    font.family: modelData.glyph ? lp.iconFont : lp.uiFont
                                                    font.pixelSize: 12
                                                    font.weight: Font.DemiBold
                                                }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.name || ""
                                                color: isSel ? "#0f131a" : "#d0dce8"
                                                font.family: lp.uiFont
                                                font.pixelSize: 13
                                                font.weight: isSel ? Font.DemiBold : Font.Normal
                                                elide: Text.ElideRight
                                            }
                                        }

                                        MouseArea {
                                            id: nMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: lp.selectedIdx = index
                                            onClicked: function(ev) { lp.activateItem(modelData, !!(ev.modifiers & Qt.ShiftModifier)); }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // =========================================================
                // 05. MATCHA — Centered 3-Piece Separated Zen Bento
                // =========================================================
                Component {
                    id: matchaView

                    Item {
                        anchors.fill: parent

                        Row {
                            id: bentoRow
                            anchors.centerIn: parent
                            spacing: 10
                            scale: 0.97
                            opacity: 0

                            Component.onCompleted: {
                                scale = 1.0;
                                opacity = 1.0;
                                matchaInput.forceActiveFocus();
                            }
                            Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 110 } }

                            // Left Bento Card: Warm Moss Search + List
                            Rectangle {
                                width: 454
                                height: 476
                                radius: 18
                                color: "#F0111613"
                                border.width: 1
                                border.color: "#2E8FB596"
                                clip: true

                                MouseArea { anchors.fill: parent }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 16
                                    spacing: 12

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 44
                                        radius: 12
                                        color: "#FF18201B"
                                        border.width: 1
                                        border.color: matchaInput.activeFocus ? "#8fb596" : "#248FB596"

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 14
                                            anchors.rightMargin: 14
                                            spacing: 10

                                            Text {
                                                text: "茶"
                                                color: "#8fb596"
                                                font.family: "Noto Sans CJK JP"
                                                font.pixelSize: 14
                                            }

                                            TextInput {
                                                id: matchaInput
                                                Layout.fillWidth: true
                                                color: "#e6e2d3"
                                                selectionColor: "#8fb596"
                                                selectedTextColor: "#111613"
                                                font.family: lp.uiFont
                                                font.pixelSize: 14
                                                clip: true
                                                selectByMouse: true
                                                Component.onCompleted: text = lp.query
                                                Connections {
                                                    target: lp
                                                    function onQueryChanged() { if (matchaInput.text !== lp.query) matchaInput.text = lp.query; }
                                                }
                                                onTextChanged: if (lp.query !== text) { lp.query = text; lp.selectedIdx = 0; }
                                                Keys.onPressed: function(ev) { lp.handleKey(ev, matchaInput, 1); }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: matchaInput.text === ""
                                                    text: "Search..."
                                                    color: "#637065"
                                                    font.family: lp.uiFont
                                                    font.pixelSize: 14
                                                }
                                            }

                                            Text {
                                                visible: lp.calcResult !== ""
                                                text: "= " + lp.calcResult
                                                color: "#8fb596"
                                                font.family: lp.monoFont
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: lp.copyCalc() }
                                            }
                                        }
                                    }

                                    ListView {
                                        id: matchaList
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        model: lp.filteredItems
                                        currentIndex: lp.selectedIdx
                                        spacing: 4
                                        clip: true
                                        boundsBehavior: Flickable.StopAtBounds

                                        Connections {
                                            target: lp
                                            function onKeyboardMoved() {
                                                if (lp.selectedIdx >= 0) matchaList.positionViewAtIndex(lp.selectedIdx, ListView.Contain);
                                            }
                                        }
                                        SlimScrollBar { target: matchaList }

                                        delegate: Rectangle {
                                            readonly property bool isSel: index === lp.selectedIdx
                                            width: matchaList.width - (matchaList.contentHeight > matchaList.height + 1 ? 10 : 0)
                                            height: 44
                                            radius: 11
                                            color: isSel ? "#248FB596" : (mMa.containsMouse ? "#0EFFFFFF" : "transparent")
                                            border.width: isSel ? 1 : 0
                                            border.color: "#558FB596"

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 12
                                                anchors.rightMargin: 12
                                                spacing: 12

                                                Item {
                                                    Layout.preferredWidth: 24; Layout.preferredHeight: 24
                                                    IconImage {
                                                        anchors.centerIn: parent
                                                        visible: modelData.iconUrl !== ""
                                                        source: modelData.iconUrl
                                                        implicitSize: 22
                                                        mipmap: true
                                                    }
                                                    Text {
                                                        anchors.centerIn: parent
                                                        visible: modelData.iconUrl === ""
                                                        text: modelData.glyph || modelData.initial || "A"
                                                        color: "#8fb596"
                                                        font.family: modelData.glyph ? lp.iconFont : lp.uiFont
                                                        font.pixelSize: 12
                                                        font.weight: Font.DemiBold
                                                    }
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.name || ""
                                                    color: isSel ? "#f5f2e6" : "#c8c5b8"
                                                    font.family: lp.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: isSel ? Font.DemiBold : Font.Normal
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            MouseArea {
                                                id: mMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onEntered: lp.selectedIdx = index
                                                onClicked: function(ev) { lp.activateItem(modelData, !!(ev.modifiers & Qt.ShiftModifier)); }
                                            }
                                        }
                                    }
                                }
                            }

                            // Right Bento Stack: Pure Live Wallpaper + Live App Spotlight
                            Column {
                                width: 296
                                spacing: 10

                                Rectangle {
                                    width: parent.width
                                    height: 286
                                    radius: 18
                                    color: "#171F1A"
                                    border.width: 1
                                    border.color: "#2E8FB596"
                                    clip: true

                                    MouseArea { anchors.fill: parent }
                                    Loader { anchors.fill: parent; sourceComponent: wallArtComp }
                                }

                                Rectangle {
                                    width: parent.width
                                    height: 180
                                    radius: 18
                                    color: "#F0111613"
                                    border.width: 1
                                    border.color: "#2E8FB596"

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: lp.activateSelected(false)
                                    }

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 18
                                        spacing: 8
                                        visible: lp.selectedItem !== null

                                        Item {
                                            Layout.preferredWidth: 48
                                            Layout.preferredHeight: 48

                                            IconImage {
                                                anchors.centerIn: parent
                                                visible: !!(lp.selectedItem && lp.selectedItem.iconUrl !== "")
                                                source: lp.selectedItem ? lp.selectedItem.iconUrl : ""
                                                implicitSize: 44
                                                mipmap: true
                                            }

                                            Rectangle {
                                                anchors.centerIn: parent
                                                visible: !!(lp.selectedItem && lp.selectedItem.iconUrl === "")
                                                width: 44; height: 44; radius: 12
                                                color: "#248FB596"
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: lp.selectedItem ? (lp.selectedItem.glyph || lp.selectedItem.initial || "A") : ""
                                                    color: "#8fb596"
                                                    font.family: (lp.selectedItem && lp.selectedItem.glyph) ? lp.iconFont : lp.uiFont
                                                    font.pixelSize: 18
                                                    font.weight: Font.DemiBold
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: lp.selectedItem ? lp.selectedItem.name : ""
                                            color: "#e6e2d3"
                                            font.family: lp.uiFont
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: (lp.selectedItem && lp.selectedItem.subtitle) ? lp.selectedItem.subtitle : "Application"
                                            color: "#7a897c"
                                            font.family: lp.uiFont
                                            font.pixelSize: 12
                                            wrapMode: Text.WordWrap
                                            maximumLineCount: 2
                                            elide: Text.ElideRight
                                        }

                                        Item { Layout.fillHeight: true }
                                    }
                                }
                            }
                        }
                    }
                }

                // =========================================================
                // 06. TERRACOTTA — Centered Framed Cover + 3-Col Clay Tiles
                // =========================================================
                Component {
                    id: terracottaView

                    Item {
                        anchors.fill: parent

                        Rectangle {
                            id: terraCard
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 80, 790)
                            height: Math.min(parent.height - 100, 504)
                            radius: 18
                            color: "#F2140F0C"
                            border.width: 1
                            border.color: "#36D97757"
                            clip: true
                            scale: 0.97
                            opacity: 0

                            Component.onCompleted: {
                                scale = 1.0;
                                opacity = 1.0;
                                terraInput.forceActiveFocus();
                            }
                            Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 110 } }

                            MouseArea { anchors.fill: parent }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 16
                                spacing: 14

                                // Inset framed wallpaper cover with embedded floating search
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 164
                                    radius: 13
                                    color: "#1E1612"
                                    border.width: 1
                                    border.color: "#38E8B88A"
                                    clip: true

                                    Loader { anchors.fill: parent; sourceComponent: wallArtComp }

                                    Rectangle {
                                        anchors.fill: parent
                                        gradient: Gradient {
                                            orientation: Gradient.Vertical
                                            GradientStop { position: 0.0; color: "#14140F0C" }
                                            GradientStop { position: 0.55; color: "#44140F0C" }
                                            GradientStop { position: 1.0; color: "#DA140F0C" }
                                        }
                                    }

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        anchors.margins: 14
                                        height: 44
                                        radius: 11
                                        color: "#E81B1410"
                                        border.width: 1
                                        border.color: terraInput.activeFocus ? "#d97757" : "#34E8B88A"

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 14
                                            anchors.rightMargin: 14
                                            spacing: 10

                                            Text {
                                                text: "陶"
                                                color: "#e8b88a"
                                                font.family: "Noto Sans CJK JP"
                                                font.pixelSize: 14
                                            }

                                            TextInput {
                                                id: terraInput
                                                Layout.fillWidth: true
                                                color: "#f2e9df"
                                                selectionColor: "#d97757"
                                                selectedTextColor: "#140f0c"
                                                font.family: lp.uiFont
                                                font.pixelSize: 14
                                                clip: true
                                                selectByMouse: true
                                                Component.onCompleted: text = lp.query
                                                Connections {
                                                    target: lp
                                                    function onQueryChanged() { if (terraInput.text !== lp.query) terraInput.text = lp.query; }
                                                }
                                                onTextChanged: if (lp.query !== text) { lp.query = text; lp.selectedIdx = 0; }
                                                Keys.onPressed: function(ev) { lp.handleKey(ev, terraInput, 3); }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: terraInput.text === ""
                                                    text: "Search..."
                                                    color: "#8f7d6e"
                                                    font.family: lp.uiFont
                                                    font.pixelSize: 14
                                                }
                                            }

                                            Text {
                                                visible: lp.calcResult !== ""
                                                text: "= " + lp.calcResult
                                                color: "#e8b88a"
                                                font.family: lp.monoFont
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: lp.copyCalc() }
                                            }
                                        }
                                    }
                                }

                                // 3-column compact clay pills
                                GridView {
                                    id: terraGrid
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    model: lp.filteredItems
                                    currentIndex: lp.selectedIdx
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds
                                    cellWidth: Math.max(160, Math.floor((width - 10) / 3))
                                    cellHeight: 52

                                    Connections {
                                        target: lp
                                        function onKeyboardMoved() {
                                            if (lp.selectedIdx >= 0) terraGrid.positionViewAtIndex(lp.selectedIdx, GridView.Contain);
                                        }
                                    }
                                    SlimScrollBar { target: terraGrid }

                                    delegate: Item {
                                        width: terraGrid.cellWidth
                                        height: terraGrid.cellHeight
                                        readonly property bool isSel: index === lp.selectedIdx

                                        Rectangle {
                                            anchors.fill: parent
                                            anchors.margins: 4
                                            radius: 10
                                            color: isSel ? "#d97757" : (tMa.containsMouse ? "#1CE8B88A" : "#FF1C1511")
                                            border.width: 1
                                            border.color: isSel ? "#e8b88a" : "#1CD97757"
                                            Behavior on color { ColorAnimation { duration: 100 } }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 11
                                                anchors.rightMargin: 11
                                                spacing: 10

                                                Item {
                                                    Layout.preferredWidth: 24; Layout.preferredHeight: 24
                                                    IconImage {
                                                        anchors.centerIn: parent
                                                        visible: modelData.iconUrl !== ""
                                                        source: modelData.iconUrl
                                                        implicitSize: 22
                                                        mipmap: true
                                                    }
                                                    Text {
                                                        anchors.centerIn: parent
                                                        visible: modelData.iconUrl === ""
                                                        text: modelData.glyph || modelData.initial || "A"
                                                        color: isSel ? "#140f0c" : "#e8b88a"
                                                        font.family: modelData.glyph ? lp.iconFont : lp.uiFont
                                                        font.pixelSize: 12
                                                        font.weight: Font.DemiBold
                                                    }
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.name || ""
                                                    color: isSel ? "#140f0c" : "#ebd8c8"
                                                    font.family: lp.uiFont
                                                    font.pixelSize: 12
                                                    font.weight: isSel ? Font.DemiBold : Font.Normal
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            MouseArea {
                                                id: tMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onEntered: lp.selectedIdx = index
                                                onClicked: function(ev) { lp.activateItem(modelData, !!(ev.modifiers & Qt.ShiftModifier)); }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // =========================================================
                // 07. YOZAKURA — Centered Plum-Veil Wallpaper Orb Gallery
                // =========================================================
                Component {
                    id: yozakuraView

                    Item {
                        anchors.fill: parent

                        Rectangle {
                            id: yzCard
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 80, 680)
                            height: Math.min(parent.height - 100, 524)
                            radius: 24
                            color: "#120D15"
                            border.width: 1
                            border.color: "#3ADFA3B7"
                            clip: true
                            scale: 0.96
                            opacity: 0

                            Component.onCompleted: {
                                scale = 1.0;
                                opacity = 1.0;
                                yzInput.forceActiveFocus();
                            }
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 120 } }

                            MouseArea { anchors.fill: parent }

                            Loader { anchors.fill: parent; sourceComponent: wallArtComp }

                            Rectangle {
                                anchors.fill: parent
                                gradient: Gradient {
                                    orientation: Gradient.Vertical
                                    GradientStop { position: 0.0; color: "#C60E0B10" }
                                    GradientStop { position: 0.45; color: "#DC0E0B10" }
                                    GradientStop { position: 1.0; color: "#F20E0B10" }
                                }
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 24
                                anchors.rightMargin: 24
                                anchors.topMargin: 24
                                anchors.bottomMargin: 18
                                spacing: 18

                                // Centered blossom capsule search
                                Rectangle {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.preferredWidth: Math.min(yzCard.width - 48, 410)
                                    Layout.preferredHeight: 42
                                    radius: 21
                                    color: "#D816101B"
                                    border.width: 1
                                    border.color: yzInput.activeFocus ? "#dfa3b7" : "#3ADFA3B7"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 18
                                        anchors.rightMargin: 18
                                        spacing: 10

                                        Text {
                                            text: "桜"
                                            color: "#dfa3b7"
                                            font.family: "Noto Sans CJK JP"
                                            font.pixelSize: 14
                                        }

                                        TextInput {
                                            id: yzInput
                                            Layout.fillWidth: true
                                            color: "#f5eef2"
                                            selectionColor: "#dfa3b7"
                                            selectedTextColor: "#0e0b10"
                                            font.family: lp.uiFont
                                            font.pixelSize: 14
                                            clip: true
                                            selectByMouse: true
                                            Component.onCompleted: text = lp.query
                                            Connections {
                                                target: lp
                                                function onQueryChanged() { if (yzInput.text !== lp.query) yzInput.text = lp.query; }
                                            }
                                            onTextChanged: if (lp.query !== text) { lp.query = text; lp.selectedIdx = 0; }
                                            Keys.onPressed: function(ev) { lp.handleKey(ev, yzInput, 4); }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: yzInput.text === ""
                                                text: "Search..."
                                                color: "#8e7584"
                                                font.family: lp.uiFont
                                                font.pixelSize: 14
                                            }
                                        }

                                        Text {
                                            visible: lp.calcResult !== ""
                                            text: "= " + lp.calcResult
                                            color: "#dfa3b7"
                                            font.family: lp.monoFont
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: lp.copyCalc() }
                                        }
                                    }
                                }

                                // 4-Column Circular Blossom Orb Gallery
                                GridView {
                                    id: yzGrid
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    model: lp.filteredItems
                                    currentIndex: lp.selectedIdx
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds
                                    cellWidth: Math.max(120, Math.floor((width - 10) / 4))
                                    cellHeight: 108

                                    Connections {
                                        target: lp
                                        function onKeyboardMoved() {
                                            if (lp.selectedIdx >= 0) yzGrid.positionViewAtIndex(lp.selectedIdx, GridView.Contain);
                                        }
                                    }
                                    SlimScrollBar { target: yzGrid }

                                    delegate: Item {
                                        width: yzGrid.cellWidth
                                        height: yzGrid.cellHeight
                                        readonly property bool isSel: index === lp.selectedIdx

                                        Column {
                                            anchors.centerIn: parent
                                            width: parent.width - 12
                                            spacing: 8

                                            Rectangle {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                width: 54; height: 54
                                                radius: 27
                                                color: isSel ? "#3ADFA3B7" : (yMa.containsMouse ? "#1CDFA3B7" : "#6618121C")
                                                border.width: isSel ? 2 : 1
                                                border.color: isSel ? "#dfa3b7" : "#2ADFA3B7"
                                                scale: isSel ? 1.06 : 1.0
                                                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                                                Behavior on color { ColorAnimation { duration: 100 } }

                                                IconImage {
                                                    anchors.centerIn: parent
                                                    visible: modelData.iconUrl !== ""
                                                    source: modelData.iconUrl
                                                    implicitSize: 32
                                                    mipmap: true
                                                }

                                                Text {
                                                    anchors.centerIn: parent
                                                    visible: modelData.iconUrl === ""
                                                    text: modelData.glyph || modelData.initial || "A"
                                                    color: isSel ? "#ffffff" : "#dfa3b7"
                                                    font.family: modelData.glyph ? lp.iconFont : lp.uiFont
                                                    font.pixelSize: 18
                                                    font.weight: Font.DemiBold
                                                }
                                            }

                                            Text {
                                                width: parent.width
                                                text: modelData.name || ""
                                                color: isSel ? "#ffffff" : "#d8c3cf"
                                                font.family: lp.uiFont
                                                font.pixelSize: 12
                                                font.weight: isSel ? Font.DemiBold : Font.Normal
                                                horizontalAlignment: Text.AlignHCenter
                                                elide: Text.ElideRight
                                            }
                                        }

                                        MouseArea {
                                            id: yMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: lp.selectedIdx = index
                                            onClicked: function(ev) { lp.activateItem(modelData, !!(ev.modifiers & Qt.ShiftModifier)); }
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
