import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

Item {
    id: fm

    // Theme bindings from ShellRoot
    property string themeId: "sumi-ink"
    property color accentColor: "#dc2626"
    property color accentAlt: "#991b1b"
    property color fgOnAccent: "#ffffff"
    property color borderColor: "#1EFFFFFF"
    property int panelRadius: 10

    readonly property string uiFont: "Inter"
    readonly property string monoFont: "JetBrainsMono Nerd Font"
    readonly property string iconFont: "JetBrainsMono Nerd Font"
    readonly property string helperPath: Quickshell.env("HOME") + "/.config/personal_scripts/qs-filechooser-helper.py"

    // Window visibility (LazyLoaded = 0 KB idle RAM)
    property bool open: false

    // Tabs: [{ dir, backStack, forwardStack }]
    property var tabs: []
    property int currentTab: 0

    // Active directory state
    property string currentDir: ""
    property string parentDir: ""
    property bool isGvfs: false
    property bool inTrash: false
    property string diskFree: ""
    property string errorMsg: ""
    property string statusToast: ""

    // Centralized hover tooltip (rendered at top z-layer, never clipped)
    property string tipText: ""
    property real tipAnchorX: 0
    property real tipAnchorY: 0

    function showTip(item, rootItem, text) {
        if (!item || !rootItem || !text) {
            fm.tipText = "";
            return;
        }
        var p = item.mapToItem(rootItem, item.width / 2, item.height + 6);
        fm.tipAnchorX = p.x;
        fm.tipAnchorY = p.y;
        fm.tipText = text;
    }

    function hideTip() {
        fm.tipText = "";
    }

    // Sidebar state
    property var places: []
    property var bookmarks: []
    property var devices: []

    // Entries & view state
    property var allEntries: []
    property var searchResults: []
    property bool recursiveMode: false
    property string searchQuery: ""
    property bool showHidden: false
    property string sortBy: "name"
    property bool sortDesc: false
    property bool gridView: false
    property bool showPreview: true

    // Inline prompt bars
    property string promptMode: "" // "" | "mkdir" | "touch" | "rename" | "delete"
    property string promptTargetPath: ""
    property bool pathEditMode: false

    // Selection
    property int activeIndex: -1
    property var selectedPaths: []
    property int anchorIndex: -1

    // Internal file clipboard (for copy/cut/paste across tabs & USB/MTP)
    property string clipOp: "" // "" | "copy" | "cut"
    property var clipPaths: []

    // Live transfer progress (byte-level via Gio.File.copy)
    property bool transferring: false
    property int transferDone: 0
    property int transferTotal: 0
    property int transferPct: 0
    property string transferBytes: ""
    property string transferSpeed: ""
    property string transferCurrent: ""

    // Persistent stdio worker bookkeeping
    property int workerSeq: 0
    property var workerMeta: ({})
    property var workerQueue: []

    function sendWorker(cmd, args, meta) {
        fm.workerSeq += 1;
        var rid = fm.workerSeq;
        if (meta) {
            var m = fm.workerMeta;
            m[String(rid)] = meta;
            fm.workerMeta = m;
        }
        var line = JSON.stringify({ rid: rid, cmd: cmd, args: args || [] }) + "\n";
        if (workerProc.running) {
            workerProc.write(line);
        } else {
            var q = fm.workerQueue.slice();
            q.push(line);
            fm.workerQueue = q;
        }
        return rid;
    }

    function flushWorkerQueue() {
        if (!workerProc.running || fm.workerQueue.length === 0)
            return;
        var q = fm.workerQueue.slice();
        fm.workerQueue = [];
        for (var i = 0; i < q.length; i++)
            workerProc.write(q[i]);
    }

    // Preview
    property string previewPath: ""
    property string previewText: ""

    // Context menu
    property bool ctxOpen: false
    property real ctxX: 0
    property real ctxY: 0
    property var ctxEntry: null

    readonly property string currentDirName: {
        if (fm.inTrash) return "Trash";
        if (!fm.currentDir) return "Files";
        if (fm.currentDir === "/") return "/";
        var home = Quickshell.env("HOME") || "";
        if (fm.currentDir === home) return "Home";
        var parts = fm.currentDir.split("/").filter(function(p) { return p !== ""; });
        return parts.length > 0 ? parts[parts.length - 1] : fm.currentDir;
    }

    readonly property var displayedEntries: {
        if (fm.recursiveMode && fm.searchQuery.trim() !== "")
            return fm.searchResults;
        var q = fm.searchQuery.trim().toLowerCase();
        if (q === "")
            return fm.allEntries;
        var out = [];
        for (var i = 0; i < fm.allEntries.length; i++) {
            if (fm.allEntries[i].name.toLowerCase().indexOf(q) !== -1)
                out.push(fm.allEntries[i]);
        }
        return out;
    }

    readonly property var activeEntry: {
        if (fm.activeIndex >= 0 && fm.activeIndex < fm.displayedEntries.length)
            return fm.displayedEntries[fm.activeIndex];
        return null;
    }

    readonly property bool currentDirBookmarked: {
        for (var i = 0; i < fm.bookmarks.length; i++) {
            if (fm.bookmarks[i].path === fm.currentDir)
                return true;
        }
        return false;
    }

    readonly property var breadcrumbs: {
        var dir = fm.currentDir;
        if (!dir) return [];
        var home = Quickshell.env("HOME") || "";
        var trashRoot = home + "/.local/share/Trash/files";
        var crumbs = [];
        if (home !== "" && (dir === trashRoot || dir.indexOf(trashRoot + "/") === 0)) {
            crumbs.push({ label: "󰩺 Trash", path: trashRoot });
            var trel = dir.substring(trashRoot.length);
            var tparts = trel.split("/").filter(function(p) { return p !== ""; });
            var tacc = trashRoot;
            for (var t = 0; t < tparts.length; t++) {
                tacc += "/" + tparts[t];
                crumbs.push({ label: tparts[t], path: tacc });
            }
            return crumbs;
        }
        if (home !== "" && (dir === home || dir.indexOf(home + "/") === 0)) {
            crumbs.push({ label: "~", path: home });
            var rel = dir.substring(home.length);
            var parts = rel.split("/").filter(function(p) { return p !== ""; });
            var acc = home;
            for (var i = 0; i < parts.length; i++) {
                acc += "/" + parts[i];
                crumbs.push({ label: parts[i], path: acc });
            }
        } else {
            crumbs.push({ label: "/", path: "/" });
            var parts2 = dir.split("/").filter(function(p) { return p !== ""; });
            var acc2 = "";
            for (var j = 0; j < parts2.length; j++) {
                acc2 += "/" + parts2[j];
                crumbs.push({ label: parts2[j], path: acc2 });
            }
        }
        return crumbs;
    }

    function tabLabel(dir) {
        if (!dir) return "Files";
        if (dir === "/") return "/";
        var home = Quickshell.env("HOME") || "";
        if (dir === home + "/.local/share/Trash/files") return "Trash";
        if (dir === home) return "Home";
        var parts = dir.split("/").filter(function(p) { return p !== ""; });
        return parts.length > 0 ? parts[parts.length - 1] : dir;
    }

    function toFileUrl(path) {
        if (!path) return "";
        return "file://" + path
            .replace(/%/g, "%25")
            .replace(/#/g, "%23")
            .replace(/\?/g, "%3F")
            .replace(/ /g, "%20");
    }

    function iconForEntry(entry) {
        if (!entry) return "󰈔";
        if (entry.isDir) return "󰉋";
        if (entry.kind === "image") return "󰈟";
        if (entry.kind === "video") return "󰈫";
        if (entry.kind === "audio") return "󰈣";
        if (entry.kind === "archive") return "󰗄";
        if (entry.kind === "pdf") return "󰈦";
        if (entry.kind === "code") return "󰈮";
        return "󰈔";
    }

    function iconColorForEntry(entry) {
        if (!entry) return "#8a8a93";
        if (entry.isDir) return fm.accentColor;
        if (entry.kind === "image") return "#7aa2c4";
        if (entry.kind === "video") return "#d97757";
        if (entry.kind === "audio") return "#dfa3b7";
        if (entry.kind === "archive") return "#cbb482";
        if (entry.kind === "pdf") return "#e06c75";
        if (entry.kind === "code") return "#8fb596";
        return "#9a9aa4";
    }

    function isPathSelected(p) {
        return fm.selectedPaths.indexOf(p) !== -1;
    }

    function showToast(msg) {
        fm.statusToast = msg;
        toastTimer.restart();
    }

    Timer {
        id: toastTimer
        interval: 3200
        repeat: false
        onTriggered: fm.statusToast = ""
    }

    // Periodic USB/MTP device check while file manager is open
    Timer {
        id: devicePollTimer
        interval: 4000
        repeat: true
        running: fm.open
        onTriggered: fm.loadPlaces()
    }

    function openManager(startDir) {
        var initial = (startDir && startDir !== "") ? startDir : (fm.currentDir || Quickshell.env("HOME") || "/");
        if (!fm.open) {
            fm.tabs = [{ dir: initial, backStack: [], forwardStack: [] }];
            fm.currentTab = 0;
            fm.promptMode = "";
            fm.pathEditMode = false;
            fm.ctxOpen = false;
            fm.open = true;
            fm.loadPlaces();
            fm.navigateTo(initial, false);
        } else if (startDir && startDir !== "") {
            fm.addTab(startDir);
        }
    }

    function toggle(startDir) {
        if (fm.open && (!startDir || startDir === "")) {
            fm.open = false;
            return;
        }
        fm.openManager(startDir);
    }

    function close() {
        fm.ctxOpen = false;
        fm.open = false;
    }

    function addTab(dir) {
        var target = (dir && dir !== "") ? dir : (fm.currentDir || Quickshell.env("HOME") || "/");
        var list = fm.tabs.slice();
        list.push({ dir: target, backStack: [], forwardStack: [] });
        fm.tabs = list;
        fm.currentTab = list.length - 1;
        fm.navigateTo(target, false);
    }

    function switchTab(idx) {
        if (idx < 0 || idx >= fm.tabs.length)
            return;
        fm.currentTab = idx;
        fm.navigateTo(fm.tabs[idx].dir, false);
    }

    function closeTab(idx) {
        if (fm.tabs.length <= 1) {
            fm.close();
            return;
        }
        var list = fm.tabs.slice();
        list.splice(idx, 1);
        fm.tabs = list;
        var nextIdx = Math.min(fm.currentTab, list.length - 1);
        fm.currentTab = nextIdx;
        fm.navigateTo(list[nextIdx].dir, false);
    }

    function updateCurrentTab(dir, back, fwd) {
        if (fm.currentTab < 0 || fm.currentTab >= fm.tabs.length)
            return;
        var list = fm.tabs.slice();
        var cur = list[fm.currentTab];
        list[fm.currentTab] = {
            dir: dir !== undefined ? dir : cur.dir,
            backStack: back !== undefined ? back : cur.backStack,
            forwardStack: fwd !== undefined ? fwd : cur.forwardStack
        };
        fm.tabs = list;
    }

    function currentBackStack() {
        if (fm.currentTab >= 0 && fm.currentTab < fm.tabs.length)
            return fm.tabs[fm.currentTab].backStack || [];
        return [];
    }

    function currentForwardStack() {
        if (fm.currentTab >= 0 && fm.currentTab < fm.tabs.length)
            return fm.tabs[fm.currentTab].forwardStack || [];
        return [];
    }

    function loadPlaces() {
        fm.sendWorker("places", []);
    }

    function navigateTo(dir, pushHistory) {
        if (!dir || dir === "")
            return;
        var bs = fm.currentBackStack().slice();
        var fs = fm.currentForwardStack().slice();
        if (pushHistory && fm.currentDir !== "" && fm.currentDir !== dir) {
            bs.push(fm.currentDir);
            if (bs.length > 40) bs.shift();
            fs = [];
        }
        fm.updateCurrentTab(dir, bs, fs);
        fm.searchQuery = "";
        fm.recursiveMode = false;
        fm.searchResults = [];
        fm.pathEditMode = false;
        fm.promptMode = "";
        fm.ctxOpen = false;
        fm.errorMsg = "";
        fm.selectedPaths = [];
        fm.activeIndex = -1;
        fm.anchorIndex = -1;
        fm.previewPath = "";
        fm.previewText = "";
        fm.refreshDir(dir);
    }

    function refreshDir(dirOverride) {
        var target = dirOverride || fm.currentDir || Quickshell.env("HOME") || "/";
        fm.sendWorker("list", [
            target,
            fm.showHidden ? "1" : "0",
            fm.sortBy,
            fm.sortDesc ? "1" : "0",
            "0",
            ""
        ]);
    }

    function runRecursiveSearch() {
        var q = fm.searchQuery.trim();
        if (q === "") {
            fm.searchResults = [];
            return;
        }
        fm.sendWorker("search", [fm.currentDir, q, fm.showHidden ? "1" : "0"]);
    }

    function goBack() {
        var bs = fm.currentBackStack().slice();
        if (bs.length === 0) return;
        var prev = bs.pop();
        var fs = fm.currentForwardStack().slice();
        if (fm.currentDir !== "") fs.push(fm.currentDir);
        fm.updateCurrentTab(prev, bs, fs);
        fm.navigateTo(prev, false);
    }

    function goForward() {
        var fs = fm.currentForwardStack().slice();
        if (fs.length === 0) return;
        var nxt = fs.pop();
        var bs = fm.currentBackStack().slice();
        if (fm.currentDir !== "") bs.push(fm.currentDir);
        fm.updateCurrentTab(nxt, bs, fs);
        fm.navigateTo(nxt, false);
    }

    function goUp() {
        if (fm.parentDir !== "")
            fm.navigateTo(fm.parentDir, true);
    }

    function selectIndex(idx, modifiers) {
        var list = fm.displayedEntries;
        if (idx < 0 || idx >= list.length)
            return;
        var entry = list[idx];
        var ctrl = !!(modifiers & Qt.ControlModifier);
        var shift = !!(modifiers & Qt.ShiftModifier);

        fm.activeIndex = idx;

        if (shift && fm.anchorIndex >= 0) {
            var lo = Math.min(fm.anchorIndex, idx);
            var hi = Math.max(fm.anchorIndex, idx);
            var sel = [];
            for (var i = lo; i <= hi; i++)
                sel.push(list[i].path);
            fm.selectedPaths = sel;
        } else if (ctrl) {
            var cur = fm.selectedPaths.slice();
            var pos = cur.indexOf(entry.path);
            if (pos === -1) cur.push(entry.path);
            else cur.splice(pos, 1);
            fm.selectedPaths = cur;
            fm.anchorIndex = idx;
        } else {
            fm.selectedPaths = [entry.path];
            fm.anchorIndex = idx;
        }
        fm.updatePreview(entry);
    }

    function selectAll() {
        var list = fm.displayedEntries;
        var all = [];
        for (var i = 0; i < list.length; i++)
            all.push(list[i].path);
        fm.selectedPaths = all;
        if (all.length > 0)
            fm.showToast("Selected " + all.length + " items");
    }

    function activateIndex(idx) {
        var list = fm.displayedEntries;
        if (idx < 0 || idx >= list.length)
            return;
        var entry = list[idx];
        if (entry.isDir) {
            fm.navigateTo(entry.path, true);
        } else {
            fm.openExternal(entry.path);
        }
    }

    function updatePreview(entry) {
        if (!entry) {
            fm.previewPath = "";
            fm.previewText = "";
            return;
        }
        fm.previewPath = entry.path;
        fm.previewText = "";
        if (!entry.isDir && entry.isText) {
            fm.sendWorker("preview", [entry.path], { path: entry.path });
        }
    }

    function effectiveSelection() {
        if (fm.selectedPaths.length > 0)
            return fm.selectedPaths.slice();
        if (fm.activeEntry)
            return [fm.activeEntry.path];
        return [];
    }

    // ── FILE OPERATIONS ──
    function openExternal(path) {
        if (!path) return;
        fm.sendWorker("open", [path]);
    }

    function openInTerminal(dir) {
        fm.sendWorker("terminal", [dir || fm.currentDir]);
    }

    function stageClipboard(op) {
        var sel = fm.effectiveSelection();
        if (sel.length === 0) return;
        fm.clipOp = op;
        fm.clipPaths = sel;
        fm.showToast((op === "cut" ? "Cut " : "Copied ") + sel.length + (sel.length === 1 ? " item" : " items"));
        if (op === "copy") {
            fm.sendWorker("copy_uri", [sel]);
        }
    }

    function copyPathsToClipboard() {
        var sel = fm.effectiveSelection();
        if (sel.length === 0) sel = [fm.currentDir];
        fm.sendWorker("copy_path", [sel]);
        fm.showToast("Copied path" + (sel.length > 1 ? "s" : ""));
    }

    function pasteClipboard() {
        if (fm.transferring || fm.clipOp === "" || fm.clipPaths.length === 0)
            return;
        fm.transferring = true;
        fm.transferDone = 0;
        fm.transferTotal = fm.clipPaths.length;
        fm.transferPct = 0;
        fm.transferBytes = "";
        fm.transferSpeed = "";
        fm.transferCurrent = "Preparing…";
        pasteProc.running = false;
        pasteProc.command = [
            "python3", fm.helperPath, "paste",
            fm.clipOp,
            fm.currentDir,
            JSON.stringify(fm.clipPaths)
        ];
        pasteProc.running = true;
    }

    function trashSelection() {
        var sel = fm.effectiveSelection();
        if (sel.length === 0) return;
        fm.sendWorker("trash", [sel], { opLabel: "Moved " + sel.length + " to Trash" });
    }

    function restoreSelection() {
        var sel = fm.effectiveSelection();
        if (sel.length === 0) return;
        fm.sendWorker("restore", [sel], { opLabel: "Restored " + sel.length + (sel.length === 1 ? " item" : " items") });
    }

    function emptyTrashConfirmed() {
        fm.promptMode = "";
        fm.sendWorker("empty_trash", [], { opLabel: "Trash emptied" });
    }

    function deleteSelectionConfirmed() {
        var sel = fm.effectiveSelection();
        fm.promptMode = "";
        if (sel.length === 0) return;
        fm.sendWorker("delete", [sel], { opLabel: "Permanently deleted " + sel.length });
    }

    function submitPrompt(text) {
        var val = text.trim();
        var mode = fm.promptMode;
        fm.promptMode = "";
        if (val === "") return;

        if (mode === "mkdir") {
            fm.sendWorker("mkdir", [fm.currentDir, val], { opLabel: "Created folder " + val });
        } else if (mode === "touch") {
            fm.sendWorker("touch", [fm.currentDir, val], { opLabel: "Created file " + val });
        } else if (mode === "rename" && fm.promptTargetPath !== "") {
            fm.sendWorker("rename", [fm.promptTargetPath, val], { opLabel: "Renamed to " + val });
        }
    }

    function toggleBookmark(path) {
        var target = path || fm.currentDir;
        if (!target) return;
        var exists = false;
        for (var i = 0; i < fm.bookmarks.length; i++) {
            if (fm.bookmarks[i].path === target) { exists = true; break; }
        }
        fm.sendWorker("bookmark", [exists ? "remove" : "add", target]);
        fm.showToast(exists ? "Removed bookmark" : "Pinned bookmark");
    }

    function openDevice(dev) {
        if (!dev) return;
        if (dev.mounted && dev.path !== "") {
            fm.navigateTo(dev.path, true);
        } else {
            fm.showToast("Mounting " + dev.label + "…");
            mountProc.running = false;
            mountProc.buf = "";
            mountProc.command = ["python3", fm.helperPath, "mount", dev.uri || "", dev.device || ""];
            mountProc.running = true;
        }
    }

    function unmountDevice(dev) {
        if (!dev) return;
        var target = dev.uri || dev.path || "";
        if (target === "") return;
        fm.showToast("Unmounting " + dev.label + "…");
        unmountProc.running = false;
        unmountProc.buf = "";
        unmountProc.command = ["python3", fm.helperPath, "unmount", target];
        unmountProc.running = true;
    }

    function toggleSort(col) {
        if (fm.sortBy === col) {
            fm.sortDesc = !fm.sortDesc;
        } else {
            fm.sortBy = col;
            fm.sortDesc = (col === "mtime" || col === "size");
        }
        fm.refreshDir();
    }

    // ── PROCESSES (1 persistent stdio worker while open = ~1ms latency, 0 idle RAM when closed) ──
    Process {
        id: workerProc
        running: fm.open
        stdinEnabled: true
        command: ["python3", fm.helperPath, "worker"]

        onRunningChanged: {
            if (running)
                Qt.callLater(fm.flushWorkerQueue);
        }

        stdout: SplitParser {
            onRead: function(line) {
                var trimmed = line.trim();
                if (trimmed === "") return;
                try {
                    var msg = JSON.parse(trimmed);
                    var cmd = msg.cmd || "";
                    var data = msg.data || {};
                    var ridKey = String(msg.rid || "");
                    var meta = fm.workerMeta[ridKey];
                    if (meta) {
                        var m = fm.workerMeta;
                        delete m[ridKey];
                        fm.workerMeta = m;
                    }

                    if (cmd === "places") {
                        fm.places = data.places || [];
                        fm.bookmarks = data.bookmarks || [];
                        fm.devices = data.devices || [];
                    } else if (cmd === "list") {
                        fm.currentDir = data.dir || fm.currentDir;
                        fm.parentDir = data.parent || "";
                        fm.isGvfs = !!data.isGvfs;
                        fm.inTrash = !!data.inTrash;
                        fm.diskFree = data.diskFree || "";
                        fm.errorMsg = data.error || "";
                        fm.allEntries = data.entries || [];
                        fm.updateCurrentTab(fm.currentDir, undefined, undefined);
                        if (fm.allEntries.length > 0) {
                            fm.activeIndex = 0;
                            fm.updatePreview(fm.allEntries[0]);
                        } else {
                            fm.activeIndex = -1;
                            fm.updatePreview(null);
                        }
                    } else if (cmd === "search") {
                        fm.searchResults = data.entries || [];
                        fm.activeIndex = fm.searchResults.length > 0 ? 0 : -1;
                    } else if (cmd === "preview") {
                        if (!meta || meta.path === fm.previewPath)
                            fm.previewText = data.ok ? (data.text || "") : "";
                    } else if (cmd === "bookmark") {
                        fm.bookmarks = data.bookmarks || [];
                    } else if (cmd === "mkdir" || cmd === "touch" || cmd === "rename" || cmd === "trash" || cmd === "restore" || cmd === "empty_trash" || cmd === "delete") {
                        if (data.ok) {
                            fm.showToast((meta && meta.opLabel) ? meta.opLabel : "Done");
                            fm.selectedPaths = [];
                            fm.loadPlaces();
                            fm.refreshDir();
                        } else {
                            fm.showToast(data.error || "Operation failed");
                        }
                    }
                } catch (e) {}
            }
        }
    }

    // Background transfer process (runs independently so you can browse while copying large files)
    Process {
        id: pasteProc
        running: false
        stdout: SplitParser {
            onRead: function(line) {
                var trimmed = line.trim();
                if (trimmed === "") return;
                try {
                    var msg = JSON.parse(trimmed);
                    if (msg.progress) {
                        fm.transferDone = msg.done || 0;
                        fm.transferTotal = msg.total || 1;
                        fm.transferPct = msg.pct !== undefined ? msg.pct : 0;
                        fm.transferBytes = msg.bytesStr || "";
                        fm.transferSpeed = msg.speed || "";
                        fm.transferCurrent = msg.current || "";
                    } else if (msg.done_all) {
                        fm.transferring = false;
                        if (msg.ok) {
                            fm.showToast((fm.clipOp === "cut" ? "Moved " : "Copied ") + msg.count + (msg.count === 1 ? " item" : " items"));
                            if (fm.clipOp === "cut") {
                                fm.clipOp = "";
                                fm.clipPaths = [];
                            }
                        } else {
                            fm.showToast(msg.error || "Transfer completed with errors");
                        }
                        fm.loadPlaces();
                        fm.refreshDir();
                    }
                } catch (e) {}
            }
        }
        onExited: function() {
            if (fm.transferring) {
                fm.transferring = false;
                fm.refreshDir();
            }
        }
    }

    Process {
        id: mountProc
        running: false
        property string buf: ""
        stdout: SplitParser {
            splitMarker: ""
            onRead: function(chunk) { mountProc.buf += chunk; }
        }
        onExited: function(code) {
            if (code !== 0 || mountProc.buf.trim() === "") return;
            try {
                var data = JSON.parse(mountProc.buf);
                if (data.ok && data.path) {
                    fm.loadPlaces();
                    fm.navigateTo(data.path, true);
                    fm.showToast("Device mounted");
                } else {
                    fm.showToast(data.error || "Could not mount device");
                }
            } catch (e) {}
        }
    }

    Process {
        id: unmountProc
        running: false
        property string buf: ""
        stdout: SplitParser {
            splitMarker: ""
            onRead: function(chunk) { unmountProc.buf += chunk; }
        }
        onExited: function(code) {
            fm.loadPlaces();
            try {
                var data = JSON.parse(unmountProc.buf);
                fm.showToast(data.ok ? "Safely ejected" : (data.error || "Unmount failed"));
            } catch (e) {}
            if (fm.isGvfs || fm.currentDir.indexOf("/run/media/") !== -1)
                fm.navigateTo(Quickshell.env("HOME") || "/", false);
        }
    }

    // ── LAZY-LOADED TILEABLE XDG_TOPLEVEL WINDOW (0 KB IDLE RAM) ──
    LazyLoader {
        active: fm.open

        FloatingWindow {
            id: fmWin
            title: "Files — " + fm.currentDirName
            implicitWidth: 1120
            implicitHeight: 700
            minimumSize: Qt.size(720, 460)
            color: "#FF0C0C10"
            visible: true

            onVisibleChanged: {
                if (!visible && fm.open)
                    fm.open = false;
            }

            Item {
                id: fmRoot
                anchors.fill: parent
                focus: true

                Component.onCompleted: fmRoot.forceActiveFocus()

                function openPrompt(mode, initialText, targetPath) {
                    fm.ctxOpen = false;
                    fm.promptMode = mode;
                    fm.promptTargetPath = targetPath || "";
                    promptInput.text = initialText || "";
                    promptInput.forceActiveFocus();
                    if (mode === "rename" && initialText) {
                        var dot = initialText.lastIndexOf(".");
                        if (dot > 0) promptInput.select(0, dot);
                        else promptInput.selectAll();
                    }
                }

                // Keyboard shortcuts
                Keys.onPressed: function(ev) {
                    var ctrl = !!(ev.modifiers & Qt.ControlModifier);
                    var alt = !!(ev.modifiers & Qt.AltModifier);
                    var shift = !!(ev.modifiers & Qt.ShiftModifier);

                    if (ev.key === Qt.Key_Escape) {
                        if (fm.ctxOpen) {
                            fm.ctxOpen = false;
                        } else if (fm.promptMode !== "") {
                            fm.promptMode = "";
                            fmRoot.forceActiveFocus();
                        } else if (fm.pathEditMode) {
                            fm.pathEditMode = false;
                            fmRoot.forceActiveFocus();
                        } else if (fm.searchQuery !== "") {
                            fm.searchQuery = "";
                            fm.recursiveMode = false;
                            fm.searchResults = [];
                            fmRoot.forceActiveFocus();
                        }
                        ev.accepted = true;
                        return;
                    }

                    if (ctrl && ev.key === Qt.Key_T) {
                        fm.addTab(fm.currentDir);
                        ev.accepted = true;
                        return;
                    }
                    if (ctrl && ev.key === Qt.Key_W) {
                        fm.closeTab(fm.currentTab);
                        ev.accepted = true;
                        return;
                    }
                    if (ctrl && ev.key === Qt.Key_H) {
                        fm.showHidden = !fm.showHidden;
                        fm.refreshDir();
                        ev.accepted = true;
                        return;
                    }
                    if (ctrl && ev.key === Qt.Key_L) {
                        fm.pathEditMode = true;
                        pathInput.text = fm.currentDir;
                        pathInput.forceActiveFocus();
                        pathInput.selectAll();
                        ev.accepted = true;
                        return;
                    }
                    if (ctrl && shift && ev.key === Qt.Key_F) {
                        fm.recursiveMode = true;
                        searchInput.forceActiveFocus();
                        searchInput.selectAll();
                        ev.accepted = true;
                        return;
                    }
                    if (ctrl && ev.key === Qt.Key_F) {
                        fm.recursiveMode = false;
                        searchInput.forceActiveFocus();
                        searchInput.selectAll();
                        ev.accepted = true;
                        return;
                    }
                    if (ctrl && shift && ev.key === Qt.Key_N) {
                        fmRoot.openPrompt("mkdir", "", "");
                        ev.accepted = true;
                        return;
                    }
                    if (ev.key === Qt.Key_F4) {
                        fm.openInTerminal(fm.currentDir);
                        ev.accepted = true;
                        return;
                    }
                    if (ev.key === Qt.Key_F5 || (ctrl && ev.key === Qt.Key_R)) {
                        fm.loadPlaces();
                        fm.refreshDir();
                        ev.accepted = true;
                        return;
                    }
                    if (alt && ev.key === Qt.Key_Left) { fm.goBack(); ev.accepted = true; return; }
                    if (alt && ev.key === Qt.Key_Right) { fm.goForward(); ev.accepted = true; return; }
                    if (alt && ev.key === Qt.Key_Up) { fm.goUp(); ev.accepted = true; return; }

                    // Don't hijack typing inside text fields
                    if (searchInput.activeFocus || pathInput.activeFocus || promptInput.activeFocus)
                        return;

                    if (ctrl && ev.key === Qt.Key_A) { fm.selectAll(); ev.accepted = true; return; }
                    if (ctrl && ev.key === Qt.Key_C) { fm.stageClipboard("copy"); ev.accepted = true; return; }
                    if (ctrl && ev.key === Qt.Key_X) { fm.stageClipboard("cut"); ev.accepted = true; return; }
                    if (ctrl && ev.key === Qt.Key_V) { fm.pasteClipboard(); ev.accepted = true; return; }

                    if (ev.key === Qt.Key_F2 && fm.activeEntry) {
                        fmRoot.openPrompt("rename", fm.activeEntry.name, fm.activeEntry.path);
                        ev.accepted = true;
                        return;
                    }
                    if (ev.key === Qt.Key_Delete) {
                        if (shift) {
                            if (fm.effectiveSelection().length > 0)
                                fm.promptMode = "delete";
                        } else {
                            fm.trashSelection();
                        }
                        ev.accepted = true;
                        return;
                    }
                    if (ev.key === Qt.Key_Slash) {
                        searchInput.forceActiveFocus();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Backspace) {
                        fm.goUp();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Down || ev.key === Qt.Key_J) {
                        if (fm.displayedEntries.length > 0) {
                            var nxt = Math.min(fm.displayedEntries.length - 1, fm.activeIndex + 1);
                            fm.selectIndex(nxt, ev.modifiers);
                            if (fm.gridView) gridList.positionViewAtIndex(nxt, GridView.Contain);
                            else fileList.positionViewAtIndex(nxt, ListView.Contain);
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Up || ev.key === Qt.Key_K) {
                        if (fm.displayedEntries.length > 0) {
                            var prv = Math.max(0, fm.activeIndex - 1);
                            fm.selectIndex(prv, ev.modifiers);
                            if (fm.gridView) gridList.positionViewAtIndex(prv, GridView.Contain);
                            else fileList.positionViewAtIndex(prv, ListView.Contain);
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                        if (fm.activeIndex >= 0 && fm.activeIndex < fm.displayedEntries.length)
                            fm.activateIndex(fm.activeIndex);
                        ev.accepted = true;
                    }
                }

                // Subtle top accent hairline (kept minimal so it doesn't clash with Hyprland window border)
                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    opacity: 0.35
                    z: 20
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 0.3; color: fm.accentColor }
                        GradientStop { position: 0.7; color: fm.accentAlt }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // ── TAB BAR + QUICK ACTIONS ──
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        color: "#FF111116"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 6

                            // Tabs strip
                            Row {
                                spacing: 4
                                Layout.fillWidth: true
                                clip: true

                                Repeater {
                                    model: fm.tabs

                                    delegate: Rectangle {
                                        readonly property bool isCur: index === fm.currentTab
                                        height: 28
                                        width: Math.min(180, Math.max(92, tabTxt.implicitWidth + 40))
                                        radius: 7
                                        color: isCur ? "#FF191922" : (tabMa.containsMouse ? "#12FFFFFF" : "transparent")
                                        border.width: 1
                                        border.color: isCur ? Qt.rgba(fm.accentColor.r, fm.accentColor.g, fm.accentColor.b, 0.55) : "#12FFFFFF"

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 6
                                            spacing: 6

                                            Text {
                                                id: tabTxt
                                                Layout.fillWidth: true
                                                text: fm.tabLabel(modelData.dir)
                                                color: isCur ? "#f2ede6" : "#8a8a93"
                                                font.family: fm.uiFont
                                                font.pixelSize: 12
                                                font.weight: isCur ? Font.Medium : Font.Normal
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                visible: fm.tabs.length > 1
                                                text: "✕"
                                                color: tabCloseMa.containsMouse ? "#f87171" : "#63636c"
                                                font.pixelSize: 10
                                                MouseArea {
                                                    id: tabCloseMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: function(ev) {
                                                        ev.accepted = true;
                                                        fm.closeTab(index);
                                                    }
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: tabMa
                                            anchors.fill: parent
                                            anchors.rightMargin: fm.tabs.length > 1 ? 20 : 0
                                            hoverEnabled: true
                                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: function(ev) {
                                                if (ev.button === Qt.MiddleButton) fm.closeTab(index);
                                                else fm.switchTab(index);
                                            }
                                        }
                                    }
                                }

                                // Add Tab (+)
                                Rectangle {
                                    id: addTabBtn
                                    width: 28
                                    height: 28
                                    radius: 7
                                    color: addTabMa.containsMouse ? "#1AFFFFFF" : "#0AFFFFFF"

                                    Text {
                                        anchors.centerIn: parent
                                        text: "+"
                                        color: "#a1a1aa"
                                        font.family: fm.monoFont
                                        font.pixelSize: 14
                                    }

                                    MouseArea {
                                        id: addTabMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: fm.showTip(addTabBtn, fmRoot, "New tab (Ctrl+T)")
                                        onExited: fm.hideTip()
                                        onClicked: fm.addTab(fm.currentDir)
                                    }
                                }
                            }

                            // Search box (inline filter or recursive fd search)
                            Rectangle {
                                Layout.preferredWidth: 230
                                Layout.preferredHeight: 28
                                radius: 7
                                color: "#14FFFFFF"
                                border.width: 1
                                border.color: searchInput.activeFocus ? fm.accentColor : "#16FFFFFF"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 6
                                    spacing: 6

                                    Text {
                                        id: searchModeIcon
                                        text: fm.recursiveMode ? "󰱼" : "󰍉"
                                        color: fm.recursiveMode ? fm.accentColor : "#71717a"
                                        font.family: fm.iconFont
                                        font.pixelSize: 13
                                        MouseArea {
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: fm.showTip(searchModeIcon, fmRoot, fm.recursiveMode ? "Deep search active (click for folder filter)" : "Filter current folder (click for deep search)")
                                            onExited: fm.hideTip()
                                            onClicked: {
                                                fm.recursiveMode = !fm.recursiveMode;
                                                if (fm.recursiveMode && fm.searchQuery.trim() !== "")
                                                    fm.runRecursiveSearch();
                                            }
                                        }
                                    }

                                    TextInput {
                                        id: searchInput
                                        Layout.fillWidth: true
                                        color: "#f2ede6"
                                        selectionColor: fm.accentColor
                                        selectedTextColor: fm.fgOnAccent
                                        font.family: fm.uiFont
                                        font.pixelSize: 12
                                        clip: true
                                        selectByMouse: true
                                        Component.onCompleted: text = fm.searchQuery
                                        Connections {
                                            target: fm
                                            function onSearchQueryChanged() {
                                                if (searchInput.text !== fm.searchQuery)
                                                    searchInput.text = fm.searchQuery;
                                            }
                                        }
                                        onTextChanged: {
                                            if (fm.searchQuery !== text) {
                                                fm.searchQuery = text;
                                                if (fm.recursiveMode) {
                                                    if (text.trim().length >= 2) searchDebounce.restart();
                                                    else fm.searchResults = [];
                                                } else {
                                                    fm.activeIndex = fm.displayedEntries.length > 0 ? 0 : -1;
                                                }
                                            }
                                        }
                                        Keys.onReturnPressed: {
                                            if (fm.recursiveMode) fm.runRecursiveSearch();
                                            else if (fm.displayedEntries.length > 0) fm.activateIndex(Math.max(0, fm.activeIndex));
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: searchInput.text === ""
                                            text: fm.recursiveMode ? "Deep search (fd)…" : "Filter folder…"
                                            color: "#63636c"
                                            font.family: fm.uiFont
                                            font.pixelSize: 12
                                        }
                                    }

                                    Text {
                                        visible: fm.searchQuery !== ""
                                        text: "✕"
                                        color: "#8a8a93"
                                        font.pixelSize: 10
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                fm.searchQuery = "";
                                                fm.searchResults = [];
                                            }
                                        }
                                    }
                                }
                            }

                            Timer {
                                id: searchDebounce
                                interval: 220
                                repeat: false
                                onTriggered: fm.runRecursiveSearch()
                            }

                            // Toolbar icon controls with crisp icons + hover tooltips
                            Repeater {
                                model: [
                                    { id: "mkdir",   icon: "󰝰", active: fm.promptMode === "mkdir", tip: "New folder (Ctrl+Shift+N)" },
                                    { id: "touch",   icon: "󰈤", active: fm.promptMode === "touch", tip: "New file" },
                                    { id: "term",    icon: "󰆍", active: false,                      tip: "Open in Kitty (F4)" },
                                    { id: "hidden",  icon: fm.showHidden ? "󰈈" : "󰈉", active: fm.showHidden, tip: "Toggle hidden (Ctrl+H)" },
                                    { id: "view",    icon: fm.gridView ? "󰕬" : "󰕰", active: false, tip: fm.gridView ? "Switch to list view" : "Switch to grid view" },
                                    { id: "preview", icon: "󰋽", active: fm.showPreview,             tip: "Toggle preview pane" }
                                ]

                                delegate: Rectangle {
                                    id: tbBtn
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 28
                                    radius: 7
                                    color: modelData.active ? Qt.rgba(fm.accentColor.r, fm.accentColor.g, fm.accentColor.b, 0.16)
                                                            : (tbMa.containsMouse ? "#1CFFFFFF" : "#0DFFFFFF")
                                    border.width: 1
                                    border.color: modelData.active ? Qt.rgba(fm.accentColor.r, fm.accentColor.g, fm.accentColor.b, 0.55) : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.icon
                                        color: modelData.active ? fm.accentColor : (tbMa.containsMouse ? "#f2ede6" : "#9a9aa4")
                                        font.family: fm.iconFont
                                        font.pixelSize: 14
                                    }

                                    MouseArea {
                                        id: tbMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: fm.showTip(tbBtn, fmRoot, modelData.tip)
                                        onExited: fm.hideTip()
                                        onClicked: {
                                            fm.hideTip();
                                            if (modelData.id === "mkdir") fmRoot.openPrompt("mkdir", "", "");
                                            else if (modelData.id === "touch") fmRoot.openPrompt("touch", "", "");
                                            else if (modelData.id === "term") fm.openInTerminal(fm.currentDir);
                                            else if (modelData.id === "hidden") { fm.showHidden = !fm.showHidden; fm.refreshDir(); }
                                            else if (modelData.id === "view") fm.gridView = !fm.gridView;
                                            else if (modelData.id === "preview") fm.showPreview = !fm.showPreview;
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: "#14FFFFFF"
                        }
                    }

                    // ── NAVIGATION + BREADCRUMBS BAR ──
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        color: "#FF0E0E13"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 12
                            spacing: 6

                            // Back / Forward / Up / Refresh
                            Repeater {
                                model: [
                                    { id: "back", icon: "󰁍", en: fm.currentBackStack().length > 0,    tip: "Back (Alt+Left)" },
                                    { id: "fwd",  icon: "󰁔", en: fm.currentForwardStack().length > 0, tip: "Forward (Alt+Right)" },
                                    { id: "up",   icon: "󰁝", en: fm.parentDir !== "",                  tip: "Parent folder (Alt+Up)" },
                                    { id: "ref",  icon: "󰑐", en: true,                                 tip: "Refresh folder & devices (F5)" }
                                ]

                                delegate: Rectangle {
                                    id: navBtn
                                    Layout.preferredWidth: 26
                                    Layout.preferredHeight: 26
                                    radius: 6
                                    color: nMa.containsMouse && modelData.en ? "#1CFFFFFF" : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.icon
                                        color: modelData.en ? "#d4d4d8" : "#44444d"
                                        font.family: fm.iconFont
                                        font.pixelSize: 14
                                    }

                                    MouseArea {
                                        id: nMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: modelData.en ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onEntered: fm.showTip(navBtn, fmRoot, modelData.tip)
                                        onExited: fm.hideTip()
                                        onClicked: {
                                            fm.hideTip();
                                            if (modelData.id === "back") fm.goBack();
                                            else if (modelData.id === "fwd") fm.goForward();
                                            else if (modelData.id === "up") fm.goUp();
                                            else if (modelData.id === "ref") { fm.loadPlaces(); fm.refreshDir(); }
                                        }
                                    }
                                }
                            }

                            // Breadcrumbs / Editable path
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 28
                                radius: 7
                                color: "#0DFFFFFF"
                                border.width: 1
                                border.color: fm.pathEditMode ? fm.accentColor : "#12FFFFFF"
                                clip: true

                                Flickable {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 54
                                    visible: !fm.pathEditMode
                                    contentWidth: crumbRow.implicitWidth
                                    contentHeight: height
                                    clip: true
                                    interactive: contentWidth > width

                                    Row {
                                        id: crumbRow
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2

                                        Repeater {
                                            model: fm.breadcrumbs

                                            delegate: Row {
                                                spacing: 2
                                                anchors.verticalCenter: parent.verticalCenter

                                                Text {
                                                    visible: index > 0
                                                    text: "›"
                                                    color: "#52525b"
                                                    font.family: fm.uiFont
                                                    font.pixelSize: 13
                                                    anchors.verticalCenter: parent.verticalCenter
                                                }

                                                Rectangle {
                                                    radius: 5
                                                    color: cMa.containsMouse ? "#1AFFFFFF" : "transparent"
                                                    implicitWidth: cLbl.implicitWidth + 10
                                                    implicitHeight: 22
                                                    anchors.verticalCenter: parent.verticalCenter

                                                    Text {
                                                        id: cLbl
                                                        anchors.centerIn: parent
                                                        text: modelData.label
                                                        color: index === fm.breadcrumbs.length - 1 ? "#f2ede6" : "#9a9aa4"
                                                        font.family: fm.uiFont
                                                        font.pixelSize: 12
                                                        font.weight: index === fm.breadcrumbs.length - 1 ? Font.Medium : Font.Normal
                                                    }

                                                    MouseArea {
                                                        id: cMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: fm.navigateTo(modelData.path, true)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Bookmark star + Edit path icons
                                Row {
                                    visible: !fm.pathEditMode
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.rightMargin: 4
                                    spacing: 2

                                    Rectangle {
                                        id: bmBtn
                                        visible: !fm.inTrash
                                        width: 22
                                        height: 22
                                        radius: 5
                                        color: bmMa.containsMouse ? "#1EFFFFFF" : "transparent"
                                        Text {
                                            anchors.centerIn: parent
                                            text: fm.currentDirBookmarked ? "󰃀" : "󰃃"
                                            color: fm.currentDirBookmarked ? fm.accentColor : "#6c6c76"
                                            font.family: fm.iconFont
                                            font.pixelSize: 12
                                        }
                                        MouseArea {
                                            id: bmMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: fm.showTip(bmBtn, fmRoot, fm.currentDirBookmarked ? "Remove folder from Bookmarks" : "Pin folder to Bookmarks")
                                            onExited: fm.hideTip()
                                            onClicked: fm.toggleBookmark(fm.currentDir)
                                        }
                                    }

                                    Rectangle {
                                        id: peBtn
                                        width: 22
                                        height: 22
                                        radius: 5
                                        color: peMa.containsMouse ? "#1EFFFFFF" : "transparent"
                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰏫"
                                            color: peMa.containsMouse ? "#f2ede6" : "#6c6c76"
                                            font.family: fm.iconFont
                                            font.pixelSize: 12
                                        }
                                        MouseArea {
                                            id: peMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: fm.showTip(peBtn, fmRoot, "Edit path directly (Ctrl+L)")
                                            onExited: fm.hideTip()
                                            onClicked: {
                                                fm.hideTip();
                                                fm.pathEditMode = true;
                                                pathInput.text = fm.currentDir;
                                                pathInput.forceActiveFocus();
                                                pathInput.selectAll();
                                            }
                                        }
                                    }
                                }

                                TextInput {
                                    id: pathInput
                                    visible: fm.pathEditMode
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: "#f2ede6"
                                    selectionColor: fm.accentColor
                                    selectedTextColor: fm.fgOnAccent
                                    font.family: fm.monoFont
                                    font.pixelSize: 12
                                    clip: true
                                    selectByMouse: true

                                    Keys.onReturnPressed: {
                                        fm.pathEditMode = false;
                                        fm.navigateTo(text.trim(), true);
                                        fmRoot.forceActiveFocus();
                                    }
                                    Keys.onEscapePressed: {
                                        fm.pathEditMode = false;
                                        fmRoot.forceActiveFocus();
                                    }
                                }
                            }

                            // Inline Trash actions inside the existing fixed-height nav bar (zero layout shift!)
                            Rectangle {
                                id: navRestoreBtn
                                visible: fm.inTrash && fm.effectiveSelection().length > 0
                                Layout.preferredWidth: navRestLbl.implicitWidth + 16
                                Layout.preferredHeight: 28
                                radius: 7
                                color: navRestMa.containsMouse ? "#24FFFFFF" : "#14FFFFFF"
                                border.width: 1
                                border.color: "#22FFFFFF"

                                Text {
                                    id: navRestLbl
                                    anchors.centerIn: parent
                                    text: "󰁯  Restore"
                                    color: "#e4e4e7"
                                    font.family: fm.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }

                                MouseArea {
                                    id: navRestMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: fm.showTip(navRestoreBtn, fmRoot, "Restore selected item(s) to original folder")
                                    onExited: fm.hideTip()
                                    onClicked: { fm.hideTip(); fm.restoreSelection(); }
                                }
                            }

                            Rectangle {
                                id: navEmptyBtn
                                visible: fm.inTrash && fm.allEntries.length > 0
                                Layout.preferredWidth: navEmpLbl.implicitWidth + 16
                                Layout.preferredHeight: 28
                                radius: 7
                                color: navEmpMa.containsMouse ? "#38dc2626" : "#22dc2626"
                                border.width: 1
                                border.color: "#44dc2626"

                                Text {
                                    id: navEmpLbl
                                    anchors.centerIn: parent
                                    text: "󰆴  Empty Trash"
                                    color: "#fca5a5"
                                    font.family: fm.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }

                                MouseArea {
                                    id: navEmpMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: fm.showTip(navEmptyBtn, fmRoot, "Permanently delete all items in Trash")
                                    onExited: fm.hideTip()
                                    onClicked: { fm.hideTip(); fm.promptMode = "empty_trash"; }
                                }
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: "#14FFFFFF"
                        }
                    }

                    // ── INLINE PROMPT BAR (New Folder / New File / Rename / Permanent Delete / Empty Trash) ──
                    Rectangle {
                        visible: fm.promptMode !== ""
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        color: (fm.promptMode === "delete" || fm.promptMode === "empty_trash") ? "#FF201014" : "#FF14141C"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 10

                            Text {
                                text: {
                                    if (fm.promptMode === "mkdir") return "󰝰  New folder:";
                                    if (fm.promptMode === "touch") return "󰈤  New file:";
                                    if (fm.promptMode === "rename") return "󰑕  Rename:";
                                    if (fm.promptMode === "empty_trash") return "󰩺  Empty Trash permanently? All trashed items will be deleted.";
                                    return "󰀪  Permanently delete " + fm.effectiveSelection().length + " item(s)? (Cannot be undone)";
                                }
                                color: (fm.promptMode === "delete" || fm.promptMode === "empty_trash") ? "#f87171" : fm.accentColor
                                font.family: fm.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Rectangle {
                                visible: fm.promptMode !== "delete" && fm.promptMode !== "empty_trash"
                                Layout.fillWidth: true
                                Layout.preferredHeight: 28
                                radius: 6
                                color: "#14FFFFFF"
                                border.width: 1
                                border.color: fm.accentColor

                                TextInput {
                                    id: promptInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: "#f2ede6"
                                    selectionColor: fm.accentColor
                                    selectedTextColor: fm.fgOnAccent
                                    font.family: fm.uiFont
                                    font.pixelSize: 12
                                    clip: true
                                    selectByMouse: true

                                    Keys.onReturnPressed: { fm.submitPrompt(text); fmRoot.forceActiveFocus(); }
                                    Keys.onEscapePressed: { fm.promptMode = ""; fmRoot.forceActiveFocus(); }
                                }
                            }

                            Item { visible: fm.promptMode === "delete" || fm.promptMode === "empty_trash"; Layout.fillWidth: true }

                            Rectangle {
                                Layout.preferredWidth: 74
                                Layout.preferredHeight: 26
                                radius: 6
                                color: "#14FFFFFF"
                                Text { anchors.centerIn: parent; text: "Cancel"; color: "#d4d4d8"; font.family: fm.uiFont; font.pixelSize: 12 }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { fm.promptMode = ""; fmRoot.forceActiveFocus(); }
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 94
                                Layout.preferredHeight: 26
                                radius: 6
                                color: (fm.promptMode === "delete" || fm.promptMode === "empty_trash") ? "#dc2626" : fm.accentColor
                                Text {
                                    anchors.centerIn: parent
                                    text: fm.promptMode === "empty_trash" ? "Empty Trash" : (fm.promptMode === "delete" ? "Delete" : "Confirm")
                                    color: (fm.promptMode === "delete" || fm.promptMode === "empty_trash") ? "#ffffff" : fm.fgOnAccent
                                    font.family: fm.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (fm.promptMode === "empty_trash") fm.emptyTrashConfirmed();
                                        else if (fm.promptMode === "delete") fm.deleteSelectionConfirmed();
                                        else fm.submitPrompt(promptInput.text);
                                        fmRoot.forceActiveFocus();
                                    }
                                }
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: "#18FFFFFF"
                        }
                    }

                    // ── LIVE TRANSFER PROGRESS BAR (byte-level via Gio.File.copy) ──
                    Rectangle {
                        visible: fm.transferring
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        color: "#FF12151C"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 12

                            Text {
                                text: "󰓦  " + (fm.clipOp === "cut" ? "Moving " : "Copying ")
                                      + (fm.transferDone + 1) + "/" + Math.max(1, fm.transferTotal)
                                      + ": " + fm.transferCurrent
                                color: "#e4e4e7"
                                font.family: fm.monoFont
                                font.pixelSize: 11
                                elide: Text.ElideMiddle
                                Layout.fillWidth: true
                            }

                            Text {
                                visible: fm.transferBytes !== "" || fm.transferSpeed !== ""
                                text: (fm.transferBytes !== "" ? fm.transferBytes + "  " : "")
                                      + (fm.transferSpeed !== "" ? "·  " + fm.transferSpeed + "  " : "")
                                      + fm.transferPct + "%"
                                color: "#9a9aa4"
                                font.family: fm.monoFont
                                font.pixelSize: 11
                            }

                            Rectangle {
                                Layout.preferredWidth: 160
                                Layout.preferredHeight: 6
                                radius: 3
                                color: "#20FFFFFF"
                                clip: true

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: parent.width * Math.max(0.04, Math.min(1.0, fm.transferPct / 100.0))
                                    radius: 3
                                    color: fm.accentColor
                                    Behavior on width { NumberAnimation { duration: 120 } }
                                }
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: "#18FFFFFF"
                        }
                    }

                    // ── MAIN 3-PANE BODY ──
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0

                        // LEFT SIDEBAR: PLACES + BOOKMARKS + USB/MTP DEVICES
                        Rectangle {
                            Layout.preferredWidth: 204
                            Layout.fillHeight: true
                            color: "#FF0E0E13"

                            Flickable {
                                anchors.fill: parent
                                anchors.margins: 10
                                contentHeight: sideCol.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds

                                ColumnLayout {
                                    id: sideCol
                                    width: parent.width
                                    spacing: 3

                                    // PLACES
                                    Text {
                                        text: "PLACES"
                                        color: "#63636c"
                                        font.family: fm.monoFont
                                        font.pixelSize: 10
                                        font.bold: true
                                        Layout.leftMargin: 8
                                        Layout.bottomMargin: 2
                                    }

                                    Repeater {
                                        model: fm.places

                                        delegate: Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 32
                                            radius: 7
                                            readonly property bool active: fm.currentDir === modelData.path
                                            color: active ? Qt.rgba(fm.accentColor.r, fm.accentColor.g, fm.accentColor.b, 0.18)
                                                          : (pMa.containsMouse ? "#14FFFFFF" : "transparent")
                                            border.width: active ? 1 : 0
                                            border.color: Qt.rgba(fm.accentColor.r, fm.accentColor.g, fm.accentColor.b, 0.45)

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 10
                                                spacing: 10

                                                Text {
                                                    text: modelData.icon
                                                    color: active ? fm.accentColor : "#8a8a93"
                                                    font.family: fm.iconFont
                                                    font.pixelSize: 14
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.label
                                                    color: active ? "#f2ede6" : "#b4b4bd"
                                                    font.family: fm.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: active ? Font.Medium : Font.Normal
                                                    elide: Text.ElideRight
                                                }

                                                Rectangle {
                                                    visible: !!(modelData.badge && modelData.badge > 0)
                                                    implicitWidth: Math.max(18, bdgTxt.implicitWidth + 10)
                                                    implicitHeight: 18
                                                    radius: 9
                                                    color: active ? Qt.rgba(fm.accentColor.r, fm.accentColor.g, fm.accentColor.b, 0.30) : "#18FFFFFF"

                                                    Text {
                                                        id: bdgTxt
                                                        anchors.centerIn: parent
                                                        text: String(modelData.badge || "")
                                                        color: active ? "#f2ede6" : "#a1a1aa"
                                                        font.family: fm.monoFont
                                                        font.pixelSize: 10
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                id: pMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: function(ev) {
                                                    if (ev.button === Qt.MiddleButton) fm.addTab(modelData.path);
                                                    else fm.navigateTo(modelData.path, true);
                                                }
                                            }
                                        }
                                    }

                                    // BOOKMARKS
                                    Text {
                                        visible: fm.bookmarks.length > 0
                                        text: "BOOKMARKS"
                                        color: "#63636c"
                                        font.family: fm.monoFont
                                        font.pixelSize: 10
                                        font.bold: true
                                        Layout.leftMargin: 8
                                        Layout.topMargin: 10
                                        Layout.bottomMargin: 2
                                    }

                                    Repeater {
                                        model: fm.bookmarks

                                        delegate: Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 30
                                            radius: 7
                                            readonly property bool active: fm.currentDir === modelData.path
                                            color: active ? Qt.rgba(fm.accentColor.r, fm.accentColor.g, fm.accentColor.b, 0.18)
                                                          : (bMa.containsMouse ? "#14FFFFFF" : "transparent")

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 6
                                                spacing: 8

                                                Text {
                                                    text: "󰃀"
                                                    color: active ? fm.accentColor : "#a1a1aa"
                                                    font.family: fm.iconFont
                                                    font.pixelSize: 13
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.label
                                                    color: active ? "#f2ede6" : "#b4b4bd"
                                                    font.family: fm.uiFont
                                                    font.pixelSize: 12
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    visible: bMa.containsMouse || bRmMa.containsMouse
                                                    text: "✕"
                                                    color: bRmMa.containsMouse ? "#f87171" : "#63636c"
                                                    font.pixelSize: 10
                                                    MouseArea {
                                                        id: bRmMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: function(ev) {
                                                            ev.accepted = true;
                                                            fm.toggleBookmark(modelData.path);
                                                        }
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                id: bMa
                                                anchors.fill: parent
                                                anchors.rightMargin: 20
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: fm.navigateTo(modelData.path, true)
                                            }
                                        }
                                    }

                                    // DEVICES (USB / MTP PHONES & EXTERNAL DRIVES)
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 8
                                        Layout.rightMargin: 4
                                        Layout.topMargin: 10
                                        Layout.bottomMargin: 2

                                        Text {
                                            text: "DEVICES"
                                            color: "#63636c"
                                            font.family: fm.monoFont
                                            font.pixelSize: 10
                                            font.bold: true
                                            Layout.fillWidth: true
                                        }

                                        Text {
                                            id: devRefIcon
                                            text: "󰑐"
                                            color: devRefMa.containsMouse ? "#f2ede6" : "#63636c"
                                            font.family: fm.iconFont
                                            font.pixelSize: 12
                                            MouseArea {
                                                id: devRefMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onEntered: fm.showTip(devRefIcon, fmRoot, "Rescan USB / MTP devices")
                                                onExited: fm.hideTip()
                                                onClicked: fm.loadPlaces()
                                            }
                                        }
                                    }

                                    Text {
                                        visible: fm.devices.length === 0
                                        text: "Plug USB / MTP phone"
                                        color: "#4a4a55"
                                        font.family: fm.uiFont
                                        font.pixelSize: 11
                                        Layout.leftMargin: 10
                                        Layout.topMargin: 2
                                    }

                                    Repeater {
                                        model: fm.devices

                                        delegate: Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 34
                                            radius: 7
                                            readonly property bool active: modelData.path !== "" && fm.currentDir.indexOf(modelData.path) === 0
                                            color: active ? Qt.rgba(fm.accentColor.r, fm.accentColor.g, fm.accentColor.b, 0.18)
                                                          : (dMa.containsMouse ? "#14FFFFFF" : "transparent")
                                            border.width: active ? 1 : 0
                                            border.color: Qt.rgba(fm.accentColor.r, fm.accentColor.g, fm.accentColor.b, 0.45)

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 6
                                                spacing: 8

                                                Text {
                                                    text: modelData.icon
                                                    color: active ? fm.accentColor : (modelData.mounted ? "#8fb596" : "#8a8a93")
                                                    font.family: fm.iconFont
                                                    font.pixelSize: 14
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 0

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.label
                                                        color: active ? "#f2ede6" : "#c4c4cc"
                                                        font.family: fm.uiFont
                                                        font.pixelSize: 12
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        text: modelData.mounted ? (modelData.isMtp ? "USB MTP" : "Mounted") : "Click to mount"
                                                        color: modelData.mounted ? "#6b8f71" : "#63636c"
                                                        font.family: fm.monoFont
                                                        font.pixelSize: 9
                                                    }
                                                }

                                                Rectangle {
                                                    id: ejBtn
                                                    visible: modelData.mounted && modelData.canUnmount
                                                    width: 22
                                                    height: 22
                                                    radius: 5
                                                    color: ejMa.containsMouse ? "#30dc2626" : "transparent"

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: "󰐥"
                                                        color: ejMa.containsMouse ? "#f87171" : "#71717a"
                                                        font.family: fm.iconFont
                                                        font.pixelSize: 12
                                                    }

                                                    MouseArea {
                                                        id: ejMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onEntered: fm.showTip(ejBtn, fmRoot, "Safely eject / unmount")
                                                        onExited: fm.hideTip()
                                                        onClicked: function(ev) {
                                                            ev.accepted = true;
                                                            fm.hideTip();
                                                            fm.unmountDevice(modelData);
                                                        }
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                id: dMa
                                                anchors.fill: parent
                                                anchors.rightMargin: (modelData.mounted && modelData.canUnmount) ? 26 : 0
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: fm.openDevice(modelData)
                                            }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.right: parent.right
                                width: 1
                                color: "#14FFFFFF"
                            }
                        }

                        // CENTER FILE PANE
                        Item {
                            id: centerPane
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            // Right-click on empty background area
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton | Qt.LeftButton
                                onClicked: function(ev) {
                                    fmRoot.forceActiveFocus();
                                    if (ev.button === Qt.RightButton) {
                                        var p = mapToItem(fmRoot, ev.x, ev.y);
                                        fm.ctxEntry = null;
                                        fm.ctxX = p.x;
                                        fm.ctxY = p.y;
                                        fm.ctxOpen = true;
                                    } else {
                                        fm.ctxOpen = false;
                                    }
                                }
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 0

                                // Column header (List mode)
                                Rectangle {
                                    visible: !fm.gridView
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 30
                                    color: "#FF101016"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 16
                                        spacing: 10

                                        Item {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "Name" + (fm.sortBy === "name" ? (fm.sortDesc ? " ↓" : " ↑") : "")
                                                color: fm.sortBy === "name" ? "#e4e4e7" : "#71717a"
                                                font.family: fm.uiFont
                                                font.pixelSize: 11
                                                font.weight: Font.Medium
                                            }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: fm.toggleSort("name") }
                                        }

                                        Item {
                                            Layout.preferredWidth: 82
                                            Layout.fillHeight: true
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.right: parent.right
                                                text: "Size" + (fm.sortBy === "size" ? (fm.sortDesc ? " ↓" : " ↑") : "")
                                                color: fm.sortBy === "size" ? "#e4e4e7" : "#71717a"
                                                font.family: fm.uiFont
                                                font.pixelSize: 11
                                                font.weight: Font.Medium
                                            }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: fm.toggleSort("size") }
                                        }

                                        Item {
                                            Layout.preferredWidth: 116
                                            Layout.fillHeight: true
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.right: parent.right
                                                text: "Modified" + (fm.sortBy === "mtime" ? (fm.sortDesc ? " ↓" : " ↑") : "")
                                                color: fm.sortBy === "mtime" ? "#e4e4e7" : "#71717a"
                                                font.family: fm.uiFont
                                                font.pixelSize: 11
                                                font.weight: Font.Medium
                                            }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: fm.toggleSort("mtime") }
                                        }
                                    }

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        height: 1
                                        color: "#12FFFFFF"
                                    }
                                }

                                // Empty / Error state
                                Item {
                                    visible: fm.displayedEntries.length === 0
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 8

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: fm.errorMsg !== "" ? "󰀦" : (fm.inTrash ? "󰩺" : "󰉖")
                                            color: "#4a4a55"
                                            font.family: fm.iconFont
                                            font.pixelSize: 34
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: fm.errorMsg !== "" ? fm.errorMsg
                                                  : (fm.searchQuery !== "" ? "No matching files"
                                                     : (fm.inTrash ? "Trash is empty" : "Empty folder"))
                                            color: "#71717a"
                                            font.family: fm.uiFont
                                            font.pixelSize: 13
                                        }
                                    }
                                }

                                // LIST VIEW
                                ListView {
                                    id: fileList
                                    visible: !fm.gridView && fm.displayedEntries.length > 0
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    model: fm.displayedEntries
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds
                                    topMargin: 4
                                    bottomMargin: 4

                                    SlimScrollBar { target: fileList }

                                    delegate: Rectangle {
                                        width: fileList.width
                                        height: 34
                                        readonly property bool isSel: fm.isPathSelected(modelData.path)
                                        readonly property bool isAct: index === fm.activeIndex
                                        readonly property bool isCut: fm.clipOp === "cut" && fm.clipPaths.indexOf(modelData.path) !== -1
                                        opacity: isCut ? 0.45 : 1.0
                                        color: isSel ? Qt.rgba(fm.accentColor.r, fm.accentColor.g, fm.accentColor.b, 0.20)
                                                     : (isAct ? "#14FFFFFF" : (rowMa.containsMouse ? "#0DFFFFFF" : "transparent"))

                                        Rectangle {
                                            visible: isSel
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            width: 2
                                            color: fm.accentColor
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 14
                                            anchors.rightMargin: 16
                                            spacing: 10

                                            Text {
                                                text: fm.iconForEntry(modelData)
                                                color: fm.iconColorForEntry(modelData)
                                                font.family: fm.iconFont
                                                font.pixelSize: 15
                                                Layout.preferredWidth: 18
                                                horizontalAlignment: Text.AlignHCenter
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.name
                                                color: isSel || isAct ? "#f5f5f7" : (modelData.isDir ? "#e4e4e7" : "#c8c8d0")
                                                font.family: fm.uiFont
                                                font.pixelSize: 13
                                                font.weight: modelData.isDir ? Font.Medium : Font.Normal
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                Layout.preferredWidth: 82
                                                text: modelData.sizeStr
                                                color: "#767680"
                                                font.family: fm.monoFont
                                                font.pixelSize: 11
                                                horizontalAlignment: Text.AlignRight
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                Layout.preferredWidth: 116
                                                text: modelData.mtimeStr
                                                color: "#767680"
                                                font.family: fm.monoFont
                                                font.pixelSize: 11
                                                horizontalAlignment: Text.AlignRight
                                                elide: Text.ElideRight
                                            }
                                        }

                                        MouseArea {
                                            id: rowMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: function(ev) {
                                                fmRoot.forceActiveFocus();
                                                if (ev.button === Qt.MiddleButton && modelData.isDir) {
                                                    fm.addTab(modelData.path);
                                                } else if (ev.button === Qt.RightButton) {
                                                    if (!fm.isPathSelected(modelData.path))
                                                        fm.selectIndex(index, Qt.NoModifier);
                                                    var p = mapToItem(fmRoot, ev.x, ev.y);
                                                    fm.ctxEntry = modelData;
                                                    fm.ctxX = p.x;
                                                    fm.ctxY = p.y;
                                                    fm.ctxOpen = true;
                                                } else {
                                                    fm.ctxOpen = false;
                                                    fm.selectIndex(index, ev.modifiers);
                                                }
                                            }
                                            onDoubleClicked: function(ev) {
                                                if (ev.button === Qt.LeftButton)
                                                    fm.activateIndex(index);
                                            }
                                        }
                                    }
                                }

                                // GRID THUMBNAIL VIEW
                                GridView {
                                    id: gridList
                                    visible: fm.gridView && fm.displayedEntries.length > 0
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    Layout.margins: 12
                                    model: fm.displayedEntries
                                    clip: true
                                    cellWidth: Math.max(128, Math.floor(width / Math.max(2, Math.floor(width / 142))))
                                    cellHeight: 142
                                    boundsBehavior: Flickable.StopAtBounds

                                    SlimScrollBar { target: gridList }

                                    delegate: Item {
                                        width: gridList.cellWidth
                                        height: gridList.cellHeight
                                        readonly property bool isSel: fm.isPathSelected(modelData.path)
                                        readonly property bool isAct: index === fm.activeIndex
                                        readonly property bool isCut: fm.clipOp === "cut" && fm.clipPaths.indexOf(modelData.path) !== -1

                                        Rectangle {
                                            anchors.fill: parent
                                            anchors.margins: 5
                                            radius: 10
                                            opacity: isCut ? 0.45 : 1.0
                                            color: isSel ? Qt.rgba(fm.accentColor.r, fm.accentColor.g, fm.accentColor.b, 0.16)
                                                         : (isAct ? "#12FFFFFF" : (gMa.containsMouse ? "#0DFFFFFF" : "transparent"))
                                            border.width: 1
                                            border.color: isSel ? Qt.rgba(fm.accentColor.r, fm.accentColor.g, fm.accentColor.b, 0.65)
                                                                : (isAct ? "#24FFFFFF" : (gMa.containsMouse ? "#14FFFFFF" : "transparent"))

                                            ColumnLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                anchors.topMargin: 10
                                                anchors.bottomMargin: 8
                                                spacing: 6

                                                Item {
                                                    Layout.fillWidth: true
                                                    Layout.fillHeight: true

                                                    Image {
                                                        visible: modelData.isImage
                                                        anchors.fill: parent
                                                        source: modelData.isImage ? fm.toFileUrl(modelData.path) : ""
                                                        fillMode: Image.PreserveAspectFit
                                                        asynchronous: true
                                                        cache: false
                                                        sourceSize: Qt.size(160, 120)
                                                    }

                                                    Text {
                                                        visible: !modelData.isImage
                                                        anchors.centerIn: parent
                                                        text: fm.iconForEntry(modelData)
                                                        color: modelData.isDir
                                                               ? Qt.rgba(fm.accentColor.r, fm.accentColor.g, fm.accentColor.b, 0.85)
                                                               : fm.iconColorForEntry(modelData)
                                                        font.family: fm.iconFont
                                                        font.pixelSize: 38
                                                    }
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 32
                                                    text: modelData.name
                                                    color: isSel ? "#f5f5f7" : "#d4d4d8"
                                                    font.family: fm.uiFont
                                                    font.pixelSize: 12
                                                    horizontalAlignment: Text.AlignHCenter
                                                    verticalAlignment: Text.AlignTop
                                                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                                    maximumLineCount: 2
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            MouseArea {
                                                id: gMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: function(ev) {
                                                    fmRoot.forceActiveFocus();
                                                    if (ev.button === Qt.MiddleButton && modelData.isDir) {
                                                        fm.addTab(modelData.path);
                                                    } else if (ev.button === Qt.RightButton) {
                                                        if (!fm.isPathSelected(modelData.path))
                                                            fm.selectIndex(index, Qt.NoModifier);
                                                        var p = mapToItem(fmRoot, ev.x, ev.y);
                                                        fm.ctxEntry = modelData;
                                                        fm.ctxX = p.x;
                                                        fm.ctxY = p.y;
                                                        fm.ctxOpen = true;
                                                    } else {
                                                        fm.ctxOpen = false;
                                                        fm.selectIndex(index, ev.modifiers);
                                                    }
                                                }
                                                onDoubleClicked: function(ev) {
                                                    if (ev.button === Qt.LeftButton)
                                                        fm.activateIndex(index);
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // RIGHT PREVIEW + QUICK ACTIONS PANE
                        Rectangle {
                            visible: fm.showPreview
                            Layout.preferredWidth: 244
                            Layout.fillHeight: true
                            color: "#FF0E0E13"

                            Rectangle {
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                width: 1
                                color: "#14FFFFFF"
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 12
                                visible: fm.activeEntry !== null

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 204
                                    radius: 10
                                    color: "#FF09090D"
                                    border.width: 1
                                    border.color: "#14FFFFFF"
                                    clip: true

                                    Image {
                                        visible: fm.activeEntry && fm.activeEntry.isImage
                                        anchors.fill: parent
                                        anchors.margins: 6
                                        source: (fm.activeEntry && fm.activeEntry.isImage) ? fm.toFileUrl(fm.activeEntry.path) : ""
                                        fillMode: Image.PreserveAspectFit
                                        asynchronous: true
                                        cache: false
                                        sourceSize: Qt.size(420, 420)
                                    }

                                    Text {
                                        visible: fm.activeEntry && !fm.activeEntry.isImage && fm.previewText !== ""
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        text: fm.previewText
                                        color: "#a1a1aa"
                                        font.family: fm.monoFont
                                        font.pixelSize: 10
                                        wrapMode: Text.WrapAnywhere
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        visible: fm.activeEntry && !fm.activeEntry.isImage && fm.previewText === ""
                                        anchors.centerIn: parent
                                        text: fm.iconForEntry(fm.activeEntry)
                                        color: fm.iconColorForEntry(fm.activeEntry)
                                        font.family: fm.iconFont
                                        font.pixelSize: 50
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: fm.activeEntry ? fm.activeEntry.name : ""
                                    color: "#f2ede6"
                                    font.family: fm.uiFont
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    wrapMode: Text.WrapAnywhere
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "Type"; color: "#63636c"; font.family: fm.uiFont; font.pixelSize: 11; Layout.fillWidth: true }
                                        Text {
                                            text: fm.activeEntry ? (fm.activeEntry.isDir ? "Folder" : (fm.activeEntry.ext ? fm.activeEntry.ext.toUpperCase() : "File")) : ""
                                            color: "#c4c4cc"
                                            font.family: fm.monoFont
                                            font.pixelSize: 11
                                        }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "Size"; color: "#63636c"; font.family: fm.uiFont; font.pixelSize: 11; Layout.fillWidth: true }
                                        Text {
                                            text: fm.activeEntry ? fm.activeEntry.sizeStr : ""
                                            color: "#c4c4cc"
                                            font.family: fm.monoFont
                                            font.pixelSize: 11
                                        }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "Modified"; color: "#63636c"; font.family: fm.uiFont; font.pixelSize: 11; Layout.fillWidth: true }
                                        Text {
                                            text: fm.activeEntry ? fm.activeEntry.mtimeStr : ""
                                            color: "#c4c4cc"
                                            font.family: fm.monoFont
                                            font.pixelSize: 11
                                        }
                                    }
                                }

                                // Quick actions row
                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 2
                                    columnSpacing: 6
                                    rowSpacing: 6

                                    Repeater {
                                        model: fm.inTrash ? [
                                            { id: "restore", label: "Restore", icon: "󰁯" },
                                            { id: "delete",  label: "Delete",  icon: "󰆴" }
                                        ] : [
                                            { id: "open",   label: "Open",   icon: "󰏌" },
                                            { id: "copy",   label: "Copy",   icon: "󰆏" },
                                            { id: "rename", label: "Rename", icon: "󰑕" },
                                            { id: "trash",  label: "Trash",  icon: "󰩺" }
                                        ]

                                        delegate: Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 30
                                            radius: 7
                                            color: qaMa.containsMouse ? "#1CFFFFFF" : "#10FFFFFF"
                                            border.width: 1
                                            border.color: "#14FFFFFF"

                                            Row {
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Text {
                                                    text: modelData.icon
                                                    color: (modelData.id === "trash" || modelData.id === "delete") ? "#f87171" : "#c4c4cc"
                                                    font.family: fm.iconFont
                                                    font.pixelSize: 12
                                                    anchors.verticalCenter: parent.verticalCenter
                                                }
                                                Text {
                                                    text: modelData.label
                                                    color: "#d4d4d8"
                                                    font.family: fm.uiFont
                                                    font.pixelSize: 11
                                                    anchors.verticalCenter: parent.verticalCenter
                                                }
                                            }

                                            MouseArea {
                                                id: qaMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (!fm.activeEntry) return;
                                                    if (modelData.id === "open") fm.activateIndex(fm.activeIndex);
                                                    else if (modelData.id === "copy") fm.stageClipboard("copy");
                                                    else if (modelData.id === "rename") fmRoot.openPrompt("rename", fm.activeEntry.name, fm.activeEntry.path);
                                                    else if (modelData.id === "trash") fm.trashSelection();
                                                    else if (modelData.id === "restore") fm.restoreSelection();
                                                    else if (modelData.id === "delete") fm.promptMode = "delete";
                                                }
                                            }
                                        }
                                    }
                                }

                                Item { Layout.fillHeight: true }
                            }
                        }
                    }

                    // ── BOTTOM STATUS & CLIPBOARD BAR ──
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        color: "#FF111116"

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            height: 1
                            color: "#14FFFFFF"
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 12

                            Text {
                                text: fm.statusToast !== ""
                                      ? fm.statusToast
                                      : (fm.selectedPaths.length > 1
                                         ? fm.selectedPaths.length + " selected"
                                         : fm.displayedEntries.length + " items")
                                color: fm.statusToast !== "" ? fm.accentColor : "#8a8a93"
                                font.family: fm.uiFont
                                font.pixelSize: 11
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            // Active Copy/Cut clipboard pill with one-click Paste!
                            Rectangle {
                                visible: fm.clipPaths.length > 0
                                Layout.preferredHeight: 22
                                Layout.preferredWidth: clipRow.implicitWidth + 14
                                radius: 6
                                color: Qt.rgba(fm.accentColor.r, fm.accentColor.g, fm.accentColor.b, 0.20)
                                border.width: 1
                                border.color: Qt.rgba(fm.accentColor.r, fm.accentColor.g, fm.accentColor.b, 0.55)

                                Row {
                                    id: clipRow
                                    anchors.centerIn: parent
                                    spacing: 8

                                    Text {
                                        text: (fm.clipOp === "cut" ? "Cut: " : "Copied: ") + fm.clipPaths.length + " · Paste here"
                                        color: "#f2ede6"
                                        font.family: fm.uiFont
                                        font.pixelSize: 11
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: fm.pasteClipboard()
                                        }
                                    }

                                    Text {
                                        text: "✕"
                                        color: "#a1a1aa"
                                        font.pixelSize: 10
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: { fm.clipOp = ""; fm.clipPaths = []; }
                                        }
                                    }
                                }
                            }

                            // GVFS / MTP indicator badge
                            Rectangle {
                                visible: fm.isGvfs
                                Layout.preferredHeight: 20
                                Layout.preferredWidth: mtpLbl.implicitWidth + 12
                                radius: 5
                                color: "#228fb596"
                                Text {
                                    id: mtpLbl
                                    anchors.centerIn: parent
                                    text: "󰄜 USB / GVFS"
                                    color: "#8fb596"
                                    font.family: fm.monoFont
                                    font.pixelSize: 10
                                }
                            }

                            Text {
                                visible: fm.diskFree !== ""
                                text: fm.diskFree
                                color: "#63636c"
                                font.family: fm.monoFont
                                font.pixelSize: 11
                            }
                        }
                    }
                }

                // ── RIGHT-CLICK CONTEXT MENU ──
                MouseArea {
                    visible: fm.ctxOpen
                    anchors.fill: parent
                    z: 40
                    onClicked: fm.ctxOpen = false
                }

                Rectangle {
                    id: ctxMenu
                    visible: fm.ctxOpen
                    width: 248
                    height: ctxCol.implicitHeight + 12
                    x: Math.max(8, Math.min(fm.ctxX, fmRoot.width - width - 8))
                    y: Math.max(8, Math.min(fm.ctxY, fmRoot.height - height - 8))
                    radius: 10
                    color: "#FF16161E"
                    border.width: 1
                    border.color: "#28FFFFFF"
                    z: 50

                    ColumnLayout {
                        id: ctxCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 6
                        spacing: 2

                        Repeater {
                            model: {
                                var e = fm.ctxEntry;
                                var items = [];
                                if (e && fm.inTrash) {
                                    items.push({ id: "restore", icon: "󰁯", label: "Restore from Trash", shortcut: "" });
                                    items.push({ id: "sep" });
                                    items.push({ id: "delete", icon: "󰆴", label: "Delete permanently", shortcut: "Shift+Del", danger: true });
                                    return items;
                                }
                                if (e) {
                                    items.push({ id: "open", icon: "󰏌", label: e.isDir ? "Open folder" : "Open", shortcut: "Enter" });
                                    if (e.isDir)
                                        items.push({ id: "newtab", icon: "󰓩", label: "Open in new tab", shortcut: "" });
                                    items.push({ id: "sep" });
                                    items.push({ id: "copy", icon: "󰆏", label: "Copy", shortcut: "Ctrl+C" });
                                    items.push({ id: "cut",  icon: "󰆐", label: "Cut",  shortcut: "Ctrl+X" });
                                }
                                if (fm.clipPaths.length > 0)
                                    items.push({ id: "paste", icon: "󰆒", label: "Paste (" + fm.clipPaths.length + ")", shortcut: "Ctrl+V" });
                                if (e) {
                                    items.push({ id: "sep" });
                                    items.push({ id: "rename", icon: "󰑕", label: "Rename", shortcut: "F2" });
                                    items.push({ id: "copypath", icon: "󰅌", label: "Copy path", shortcut: "" });
                                    if (e.isDir)
                                        items.push({ id: "bookmark", icon: "󰃀", label: "Toggle bookmark", shortcut: "" });
                                    items.push({ id: "sep" });
                                    items.push({ id: "trash", icon: "󰩺", label: "Move to Trash", shortcut: "Del", danger: true });
                                    items.push({ id: "delete", icon: "󰆴", label: "Delete permanently", shortcut: "Shift+Del", danger: true });
                                } else {
                                    if (fm.clipPaths.length > 0)
                                        items.push({ id: "sep" });
                                    items.push({ id: "mkdir", icon: "󰝰", label: "New folder", shortcut: "Ctrl+Shift+N" });
                                    items.push({ id: "touch", icon: "󰈤", label: "New file", shortcut: "" });
                                    items.push({ id: "term",  icon: "󰆍", label: "Open in Kitty", shortcut: "F4" });
                                }
                                return items;
                            }

                            delegate: Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: modelData.id === "sep" ? 7 : 30

                                Rectangle {
                                    visible: modelData.id === "sep"
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    height: 1
                                    color: "#18FFFFFF"
                                }

                                Rectangle {
                                    visible: modelData.id !== "sep"
                                    anchors.fill: parent
                                    radius: 6
                                    color: cmMa.containsMouse ? (modelData.danger ? "#28dc2626" : "#1AFFFFFF") : "transparent"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 10

                                        Text {
                                            text: modelData.icon || ""
                                            color: modelData.danger ? "#f87171" : "#a1a1aa"
                                            font.family: fm.iconFont
                                            font.pixelSize: 13
                                            Layout.preferredWidth: 16
                                            horizontalAlignment: Text.AlignHCenter
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.label || ""
                                            color: modelData.danger ? "#fca5a5" : "#e4e4e7"
                                            font.family: fm.uiFont
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            visible: !!(modelData.shortcut && modelData.shortcut !== "")
                                            text: modelData.shortcut || ""
                                            color: "#6c6c76"
                                            font.family: fm.monoFont
                                            font.pixelSize: 10
                                        }
                                    }

                                    MouseArea {
                                        id: cmMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            var target = fm.ctxEntry;
                                            fm.ctxOpen = false;
                                            if (modelData.id === "open" && target) {
                                                if (target.isDir) fm.navigateTo(target.path, true);
                                                else fm.openExternal(target.path);
                                            } else if (modelData.id === "newtab" && target) {
                                                fm.addTab(target.path);
                                            } else if (modelData.id === "copy") {
                                                fm.stageClipboard("copy");
                                            } else if (modelData.id === "cut") {
                                                fm.stageClipboard("cut");
                                            } else if (modelData.id === "paste") {
                                                fm.pasteClipboard();
                                            } else if (modelData.id === "rename" && target) {
                                                fmRoot.openPrompt("rename", target.name, target.path);
                                            } else if (modelData.id === "copypath") {
                                                fm.copyPathsToClipboard();
                                            } else if (modelData.id === "bookmark" && target) {
                                                fm.toggleBookmark(target.path);
                                            } else if (modelData.id === "restore") {
                                                fm.restoreSelection();
                                            } else if (modelData.id === "trash") {
                                                fm.trashSelection();
                                            } else if (modelData.id === "delete") {
                                                fm.promptMode = "delete";
                                            } else if (modelData.id === "mkdir") {
                                                fmRoot.openPrompt("mkdir", "", "");
                                            } else if (modelData.id === "touch") {
                                                fmRoot.openPrompt("touch", "", "");
                                            } else if (modelData.id === "term") {
                                                fm.openInTerminal(fm.currentDir);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ── GLOBAL FLOATING TOOLTIP (never clipped by toolbars/headers) ──
                Rectangle {
                    id: globalTip
                    visible: fm.tipText !== ""
                    width: globalTipTxt.implicitWidth + 16
                    height: 24
                    x: Math.max(8, Math.min(fm.tipAnchorX - width / 2, fmRoot.width - width - 8))
                    y: Math.max(8, Math.min(fm.tipAnchorY, fmRoot.height - height - 8))
                    radius: 6
                    color: "#FF181822"
                    border.width: 1
                    border.color: "#2CFFFFFF"
                    z: 95

                    Text {
                        id: globalTipTxt
                        anchors.centerIn: parent
                        text: fm.tipText
                        color: "#f2ede6"
                        font.family: fm.uiFont
                        font.pixelSize: 11
                    }
                }
            }
        }
    }
}
