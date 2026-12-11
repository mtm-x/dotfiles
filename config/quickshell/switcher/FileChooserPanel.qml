import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

Item {
    id: fc

    // Theme bindings from ShellRoot
    property string themeId: "sumi-ink"
    property color accentColor: "#dc2626"
    property color accentAlt: "#991b1b"
    property color fgOnAccent: "#ffffff"
    property color borderColor: "#1EFFFFFF"
    property int panelRadius: 12

    readonly property string uiFont: "Inter"
    readonly property string monoFont: "JetBrainsMono Nerd Font"
    readonly property string iconFont: "JetBrainsMono Nerd Font"
    readonly property string helperPath: Quickshell.env("HOME") + "/.config/personal_scripts/qs-filechooser-helper.py"

    // Dialog session state
    property bool open: false
    property string reqId: ""
    property string mode: "open" // "open" | "save" | "folder" | "save_files"
    property string dialogTitle: "Open File"
    property string acceptLabel: "Open"
    property bool multiple: false
    property bool directoryOnly: false
    property string currentDir: ""
    property string parentDir: ""
    property string saveName: ""
    property var filters: []
    property int currentFilterIdx: -1 // -1 means All files

    // Browser UI state
    property var places: []
    property var bookmarks: []
    property var devices: []
    property var allEntries: []
    property string searchQuery: ""
    property bool showHidden: false
    property string sortBy: "name" // "name" | "mtime" | "size" | "type"
    property bool sortDesc: false
    property bool gridView: false
    property bool showPreview: true
    property bool pathEditMode: false
    property bool newFolderMode: false
    property string errorMsg: ""

    // Navigation history
    property var backStack: []
    property var forwardStack: []

    // Selection state
    property int activeIndex: -1
    property var selectedPaths: []
    property int anchorIndex: -1

    // Preview state
    property string previewPath: ""
    property string previewText: ""

    // Centralized hover tooltip (rendered on top z-layer, never clipped)
    property string tipText: ""
    property real tipAnchorX: 0
    property real tipAnchorY: 0

    function showTip(item, rootItem, text) {
        if (!item || !rootItem || !text) {
            fc.tipText = "";
            return;
        }
        var p = item.mapToItem(rootItem, item.width / 2, item.height + 6);
        fc.tipAnchorX = p.x;
        fc.tipAnchorY = p.y;
        fc.tipText = text;
    }

    function hideTip() {
        fc.tipText = "";
    }

    // Persistent stdio worker bookkeeping (active only while fc.open)
    property int workerSeq: 0
    property var workerMeta: ({})
    property var workerQueue: []

    function sendWorker(cmd, args, meta) {
        fc.workerSeq += 1;
        var rid = fc.workerSeq;
        if (meta) {
            var m = fc.workerMeta;
            m[String(rid)] = meta;
            fc.workerMeta = m;
        }
        var line = JSON.stringify({ rid: rid, cmd: cmd, args: args || [] }) + "\n";
        if (fcWorkerProc.running) {
            fcWorkerProc.write(line);
        } else {
            var q = fc.workerQueue.slice();
            q.push(line);
            fc.workerQueue = q;
        }
        return rid;
    }

    function flushWorkerQueue() {
        if (!fcWorkerProc.running || fc.workerQueue.length === 0)
            return;
        var q = fc.workerQueue.slice();
        fc.workerQueue = [];
        for (var i = 0; i < q.length; i++)
            fcWorkerProc.write(q[i]);
    }

    readonly property var filteredEntries: {
        var q = fc.searchQuery.trim().toLowerCase();
        if (q === "")
            return fc.allEntries;
        var out = [];
        for (var i = 0; i < fc.allEntries.length; i++) {
            if (fc.allEntries[i].name.toLowerCase().indexOf(q) !== -1)
                out.push(fc.allEntries[i]);
        }
        return out;
    }

    readonly property var activeEntry: {
        if (fc.activeIndex >= 0 && fc.activeIndex < fc.filteredEntries.length)
            return fc.filteredEntries[fc.activeIndex];
        return null;
    }

    readonly property var breadcrumbs: {
        var dir = fc.currentDir;
        if (!dir)
            return [];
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

    readonly property bool saveTargetExists: {
        if (fc.mode !== "save")
            return false;
        var nm = fc.saveName.trim();
        if (nm === "")
            return false;
        for (var i = 0; i < fc.allEntries.length; i++) {
            if (!fc.allEntries[i].isDir && fc.allEntries[i].name === nm)
                return true;
        }
        return false;
    }

    readonly property bool canConfirm: {
        if (fc.mode === "folder" || fc.mode === "save_files")
            return fc.currentDir !== "";
        if (fc.mode === "save")
            return fc.saveName.trim() !== "" && fc.saveName.indexOf("/") === -1;
        return fc.selectedPaths.length > 0;
    }

    function toFileUrl(path) {
        if (!path)
            return "";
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
        if (entry.isDir) return fc.accentColor;
        if (entry.kind === "image") return "#7aa2c4";
        if (entry.kind === "video") return "#d97757";
        if (entry.kind === "audio") return "#dfa3b7";
        if (entry.kind === "archive") return "#cbb482";
        if (entry.kind === "pdf") return "#e06c75";
        if (entry.kind === "code") return "#8fb596";
        return "#9a9aa4";
    }

    function isPathSelected(p) {
        return fc.selectedPaths.indexOf(p) !== -1;
    }

    // IPC entry point: open from portal request JSON file
    function openFromRequest(reqFile) {
        if (fc.open && fc.reqId !== "") {
            sendResponse(fc.reqId, 1, [], -1);
        }
        readReqProc.running = false;
        readReqProc.buf = "";
        readReqProc.command = ["cat", reqFile];
        readReqProc.running = true;
    }

    // Standalone preview/test launcher
    function openStandalone(startDir) {
        if (fc.open && fc.reqId !== "") {
            sendResponse(fc.reqId, 1, [], -1);
        }
        fc.reqId = "";
        fc.mode = "open";
        fc.dialogTitle = "Select File";
        fc.acceptLabel = "Open";
        fc.multiple = true;
        fc.directoryOnly = false;
        fc.saveName = "";
        fc.filters = [];
        fc.currentFilterIdx = -1;
        fc.searchQuery = "";
        fc.pathEditMode = false;
        fc.newFolderMode = false;
        fc.errorMsg = "";
        fc.backStack = [];
        fc.forwardStack = [];
        fc.selectedPaths = [];
        fc.activeIndex = -1;
        fc.anchorIndex = -1;
        fc.previewPath = "";
        fc.previewText = "";
        fc.open = true;
        loadPlaces();
        navigateTo(startDir || Quickshell.env("HOME") || "/", false);
    }

    function cancelRequest(id) {
        if (!fc.open)
            return;
        if (id && id !== "" && fc.reqId !== id)
            return;
        fc.reqId = "";
        fc.open = false;
    }

    function sendResponse(id, status, paths, filterIdx) {
        if (!id || id === "")
            return;
        respondProc.running = false;
        respondProc.command = [
            "python3", fc.helperPath, "respond",
            id,
            String(status),
            JSON.stringify(paths || []),
            String(filterIdx !== undefined ? filterIdx : -1)
        ];
        respondProc.running = true;
    }

    function cancel() {
        var id = fc.reqId;
        fc.reqId = "";
        fc.open = false;
        sendResponse(id, 1, [], -1);
    }

    function confirm() {
        if (!fc.canConfirm)
            return;
        var out = [];
        if (fc.mode === "folder" || fc.mode === "save_files") {
            if (fc.activeEntry && fc.activeEntry.isDir && fc.selectedPaths.length === 1 && fc.selectedPaths[0] === fc.activeEntry.path) {
                out = [fc.activeEntry.path];
            } else {
                out = [fc.currentDir];
            }
        } else if (fc.mode === "save") {
            var nm = fc.saveName.trim();
            if (nm === "" || nm.indexOf("/") !== -1)
                return;
            var sep = fc.currentDir === "/" ? "" : "/";
            out = [fc.currentDir + sep + nm];
        } else {
            out = fc.selectedPaths.slice();
        }
        var id = fc.reqId;
        var fIdx = fc.currentFilterIdx;
        fc.reqId = "";
        fc.open = false;
        sendResponse(id, 0, out, fIdx);
    }

    function loadPlaces() {
        fc.sendWorker("places", []);
    }

    function openDevice(dev) {
        if (!dev)
            return;
        if (dev.mounted && dev.path !== "") {
            fc.navigateTo(dev.path, true);
        } else {
            mountProc.running = false;
            mountProc.buf = "";
            mountProc.command = ["python3", fc.helperPath, "mount", dev.uri || "", dev.device || ""];
            mountProc.running = true;
        }
    }

    function unmountDevice(dev) {
        if (!dev)
            return;
        var target = dev.uri || dev.path || "";
        if (target === "")
            return;
        unmountProc.running = false;
        unmountProc.buf = "";
        unmountProc.command = ["python3", fc.helperPath, "unmount", target];
        unmountProc.running = true;
    }

    function navigateTo(dir, pushHistory) {
        if (!dir || dir === "")
            return;
        if (pushHistory && fc.currentDir !== "" && fc.currentDir !== dir) {
            var bs = fc.backStack.slice();
            bs.push(fc.currentDir);
            if (bs.length > 40) bs.shift();
            fc.backStack = bs;
            fc.forwardStack = [];
        }
        fc.searchQuery = "";
        fc.pathEditMode = false;
        fc.newFolderMode = false;
        fc.errorMsg = "";
        fc.selectedPaths = [];
        fc.activeIndex = -1;
        fc.anchorIndex = -1;
        fc.previewPath = "";
        fc.previewText = "";
        refreshDir(dir);
    }

    function refreshDir(dirOverride) {
        var target = dirOverride || fc.currentDir || Quickshell.env("HOME") || "/";
        var filt = null;
        if (fc.currentFilterIdx >= 0 && fc.currentFilterIdx < fc.filters.length) {
            filt = fc.filters[fc.currentFilterIdx];
        }
        fc.sendWorker("list", [
            target,
            fc.showHidden ? "1" : "0",
            fc.sortBy,
            fc.sortDesc ? "1" : "0",
            fc.directoryOnly ? "1" : "0",
            filt ? JSON.stringify(filt) : ""
        ]);
    }

    function goBack() {
        if (fc.backStack.length === 0)
            return;
        var bs = fc.backStack.slice();
        var prev = bs.pop();
        var fs = fc.forwardStack.slice();
        if (fc.currentDir !== "")
            fs.push(fc.currentDir);
        fc.backStack = bs;
        fc.forwardStack = fs;
        navigateTo(prev, false);
    }

    function goForward() {
        if (fc.forwardStack.length === 0)
            return;
        var fs = fc.forwardStack.slice();
        var nxt = fs.pop();
        var bs = fc.backStack.slice();
        if (fc.currentDir !== "")
            bs.push(fc.currentDir);
        fc.backStack = bs;
        fc.forwardStack = fs;
        navigateTo(nxt, false);
    }

    function goUp() {
        if (fc.parentDir !== "")
            navigateTo(fc.parentDir, true);
    }

    function selectIndex(idx, modifiers) {
        var list = fc.filteredEntries;
        if (idx < 0 || idx >= list.length)
            return;
        var entry = list[idx];
        var ctrl = !!(modifiers & Qt.ControlModifier);
        var shift = !!(modifiers & Qt.ShiftModifier);

        fc.activeIndex = idx;

        if (fc.mode === "save") {
            if (!entry.isDir) {
                fc.saveName = entry.name;
                fc.selectedPaths = [entry.path];
            } else {
                fc.selectedPaths = [];
            }
            fc.anchorIndex = idx;
            updatePreview(entry);
            return;
        }

        if (fc.mode === "folder" || fc.mode === "save_files") {
            fc.selectedPaths = entry.isDir ? [entry.path] : [];
            fc.anchorIndex = idx;
            updatePreview(entry);
            return;
        }

        // Open file mode
        if (fc.multiple && shift && fc.anchorIndex >= 0) {
            var lo = Math.min(fc.anchorIndex, idx);
            var hi = Math.max(fc.anchorIndex, idx);
            var sel = [];
            for (var i = lo; i <= hi; i++) {
                if (!list[i].isDir)
                    sel.push(list[i].path);
            }
            fc.selectedPaths = sel;
        } else if (fc.multiple && ctrl) {
            if (!entry.isDir) {
                var cur = fc.selectedPaths.slice();
                var pos = cur.indexOf(entry.path);
                if (pos === -1) cur.push(entry.path);
                else cur.splice(pos, 1);
                fc.selectedPaths = cur;
            }
            fc.anchorIndex = idx;
        } else {
            fc.selectedPaths = entry.isDir ? [] : [entry.path];
            fc.anchorIndex = idx;
        }

        updatePreview(entry);
    }

    function activateIndex(idx) {
        var list = fc.filteredEntries;
        if (idx < 0 || idx >= list.length)
            return;
        var entry = list[idx];
        if (entry.isDir) {
            navigateTo(entry.path, true);
        } else if (fc.mode === "save") {
            fc.saveName = entry.name;
            confirm();
        } else if (fc.mode === "open") {
            if (fc.selectedPaths.indexOf(entry.path) === -1)
                fc.selectedPaths = [entry.path];
            confirm();
        }
    }

    function updatePreview(entry) {
        if (!entry) {
            fc.previewPath = "";
            fc.previewText = "";
            return;
        }
        fc.previewPath = entry.path;
        fc.previewText = "";
        if (!entry.isDir && entry.isText) {
            fc.sendWorker("preview", [entry.path], { path: entry.path });
        }
    }

    function createFolder(name) {
        var trimmed = name.trim();
        if (trimmed === "")
            return;
        fc.sendWorker("mkdir", [fc.currentDir, trimmed]);
    }

    function toggleSort(col) {
        if (fc.sortBy === col) {
            fc.sortDesc = !fc.sortDesc;
        } else {
            fc.sortBy = col;
            fc.sortDesc = (col === "mtime" || col === "size");
        }
        refreshDir();
    }

    function cycleFilter() {
        if (fc.filters.length === 0)
            return;
        if (fc.currentFilterIdx + 1 < fc.filters.length)
            fc.currentFilterIdx = fc.currentFilterIdx + 1;
        else if (fc.currentFilterIdx !== -1)
            fc.currentFilterIdx = -1;
        else
            fc.currentFilterIdx = 0;
        refreshDir();
    }

    // ── PROCESSES ──
    Process {
        id: readReqProc
        running: false
        property string buf: ""
        stdout: SplitParser {
            splitMarker: ""
            onRead: function(chunk) { readReqProc.buf += chunk; }
        }
        onExited: function(code) {
            if (code !== 0 || readReqProc.buf.trim() === "")
                return;
            try {
                var req = JSON.parse(readReqProc.buf);
                fc.reqId = req.id || "";
                fc.mode = req.mode || "open";
                fc.dialogTitle = req.title || "Select File";
                fc.acceptLabel = req.acceptLabel || "Open";
                fc.multiple = !!req.multiple;
                fc.directoryOnly = !!req.directory;
                fc.saveName = req.currentName || "";
                fc.filters = req.filters || [];
                fc.currentFilterIdx = (req.currentFilterIdx !== undefined) ? req.currentFilterIdx : -1;
                fc.searchQuery = "";
                fc.pathEditMode = false;
                fc.newFolderMode = false;
                fc.errorMsg = "";
                fc.backStack = [];
                fc.forwardStack = [];
                fc.selectedPaths = [];
                fc.activeIndex = -1;
                fc.anchorIndex = -1;
                fc.previewPath = "";
                fc.previewText = "";
                fc.open = true;
                loadPlaces();
                navigateTo(req.startDir || Quickshell.env("HOME") || "/", false);
            } catch (e) {
                fc.cancel();
            }
        }
    }

    Process {
        id: fcWorkerProc
        running: fc.open
        stdinEnabled: true
        command: ["python3", fc.helperPath, "worker"]

        onRunningChanged: {
            if (running)
                Qt.callLater(fc.flushWorkerQueue);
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
                    var meta = fc.workerMeta[ridKey];
                    if (meta) {
                        var m = fc.workerMeta;
                        delete m[ridKey];
                        fc.workerMeta = m;
                    }

                    if (cmd === "places") {
                        fc.places = data.places || [];
                        fc.bookmarks = data.bookmarks || [];
                        fc.devices = data.devices || [];
                    } else if (cmd === "list") {
                        fc.currentDir = data.dir || fc.currentDir;
                        fc.parentDir = data.parent || "";
                        fc.errorMsg = data.error || "";
                        fc.allEntries = data.entries || [];
                        fc.activeIndex = fc.allEntries.length > 0 ? 0 : -1;
                        if (fc.activeIndex >= 0)
                            fc.updatePreview(fc.allEntries[0]);
                    } else if (cmd === "preview") {
                        if (!meta || meta.path === fc.previewPath)
                            fc.previewText = data.ok ? (data.text || "") : "";
                    } else if (cmd === "mkdir") {
                        if (data.ok) {
                            fc.newFolderMode = false;
                            fc.errorMsg = "";
                            fc.navigateTo(data.path, true);
                        } else {
                            fc.errorMsg = data.error || "Could not create folder";
                        }
                    }
                } catch (e) {}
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
            if (code !== 0 || mountProc.buf.trim() === "")
                return;
            try {
                var data = JSON.parse(mountProc.buf);
                if (data.ok && data.path) {
                    fc.loadPlaces();
                    fc.navigateTo(data.path, true);
                } else {
                    fc.errorMsg = data.error || "Could not mount device";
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
            fc.loadPlaces();
            if (fc.currentDir.indexOf("/gvfs/") !== -1 || fc.currentDir.indexOf("/run/media/") !== -1)
                fc.navigateTo(Quickshell.env("HOME") || "/", false);
        }
    }

    Process {
        id: respondProc
        running: false
    }

    // ── LAZY-LOADED OVERLAY (0 KB IDLE RAM) ──
    LazyLoader {
        active: fc.open

        PanelWindow {
            id: fcWin

            property bool _focusReleased: false
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-filechooser"
            WlrLayershell.keyboardFocus: fcWin._focusReleased ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            Timer {
                interval: 60
                running: true
                onTriggered: fcWin._focusReleased = true
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Item {
                id: fcStage
                anchors.fill: parent
                focus: true

                Component.onCompleted: {
                    card.scale = 1.0;
                    if (fc.mode === "save")
                        saveNameInput.forceActiveFocus();
                    else
                        fcStage.forceActiveFocus();
                }

                // Global keyboard navigation
                Keys.onPressed: function(ev) {
                    var ctrl = !!(ev.modifiers & Qt.ControlModifier);
                    var alt = !!(ev.modifiers & Qt.AltModifier);
                    var shift = !!(ev.modifiers & Qt.ShiftModifier);

                    if (ev.key === Qt.Key_Escape) {
                        if (fc.newFolderMode) {
                            fc.newFolderMode = false;
                            fcStage.forceActiveFocus();
                        } else if (fc.pathEditMode) {
                            fc.pathEditMode = false;
                            fcStage.forceActiveFocus();
                        } else if (fc.searchQuery !== "") {
                            fc.searchQuery = "";
                            fcStage.forceActiveFocus();
                        } else {
                            fc.cancel();
                        }
                        ev.accepted = true;
                        return;
                    }

                    if (ctrl && ev.key === Qt.Key_H) {
                        fc.showHidden = !fc.showHidden;
                        fc.refreshDir();
                        ev.accepted = true;
                        return;
                    }
                    if (ctrl && ev.key === Qt.Key_L) {
                        fc.pathEditMode = true;
                        pathEditInput.text = fc.currentDir;
                        pathEditInput.forceActiveFocus();
                        pathEditInput.selectAll();
                        ev.accepted = true;
                        return;
                    }
                    if (ctrl && ev.key === Qt.Key_F) {
                        searchInput.forceActiveFocus();
                        searchInput.selectAll();
                        ev.accepted = true;
                        return;
                    }
                    if (ctrl && shift && ev.key === Qt.Key_N) {
                        fc.newFolderMode = true;
                        newFolderInput.text = "";
                        newFolderInput.forceActiveFocus();
                        ev.accepted = true;
                        return;
                    }
                    if (alt && ev.key === Qt.Key_Left) {
                        fc.goBack();
                        ev.accepted = true;
                        return;
                    }
                    if (alt && ev.key === Qt.Key_Right) {
                        fc.goForward();
                        ev.accepted = true;
                        return;
                    }
                    if (alt && ev.key === Qt.Key_Up) {
                        fc.goUp();
                        ev.accepted = true;
                        return;
                    }

                    // Don't hijack typing when a text input is focused
                    if (searchInput.activeFocus || pathEditInput.activeFocus || newFolderInput.activeFocus || saveNameInput.activeFocus)
                        return;

                    if (ev.key === Qt.Key_Slash) {
                        searchInput.forceActiveFocus();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Backspace) {
                        fc.goUp();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Down || ev.key === Qt.Key_J) {
                        if (fc.filteredEntries.length > 0) {
                            var nxt = Math.min(fc.filteredEntries.length - 1, fc.activeIndex + 1);
                            fc.selectIndex(nxt, ev.modifiers);
                            if (fc.gridView) gridList.positionViewAtIndex(nxt, GridView.Contain);
                            else fileList.positionViewAtIndex(nxt, ListView.Contain);
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Up || ev.key === Qt.Key_K) {
                        if (fc.filteredEntries.length > 0) {
                            var prv = Math.max(0, fc.activeIndex - 1);
                            fc.selectIndex(prv, ev.modifiers);
                            if (fc.gridView) gridList.positionViewAtIndex(prv, GridView.Contain);
                            else fileList.positionViewAtIndex(prv, ListView.Contain);
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                        if (fc.activeIndex >= 0 && fc.activeIndex < fc.filteredEntries.length) {
                            fc.activateIndex(fc.activeIndex);
                        } else if (fc.canConfirm) {
                            fc.confirm();
                        }
                        ev.accepted = true;
                    }
                }

                // Backdrop scrim
                Rectangle {
                    anchors.fill: parent
                    color: "#78040406"
                    MouseArea {
                        anchors.fill: parent
                        onClicked: fc.cancel()
                    }
                }

                // Main File Chooser Card (solid high-opacity dark surface, zero backdrop bleed)
                Rectangle {
                    id: card
                    anchors.centerIn: parent
                    width: Math.min(fcWin.screen.width - 100, 1080)
                    height: Math.min(fcWin.screen.height - 100, 680)
                    radius: fc.panelRadius + 4
                    color: "#F70C0C10"
                    border.width: 1
                    border.color: fc.borderColor
                    clip: true
                    scale: 0.97

                    Behavior on scale {
                        NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                    }

                    // Absorb background clicks
                    MouseArea { anchors.fill: parent }

                    // Subtle accent top crown
                    Rectangle {
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(parent.width * 0.36, 300)
                        height: 2
                        radius: 1
                        z: 5
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 0.35; color: fc.accentColor }
                            GradientStop { position: 0.65; color: fc.accentAlt }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        // ── TOP TITLE + TOOLBAR ──
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 54
                            color: "#FF111116"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 18
                                anchors.rightMargin: 14
                                spacing: 10

                                // Mode accent dot + title
                                Rectangle {
                                    width: 8
                                    height: 8
                                    radius: 4
                                    color: fc.accentColor
                                }

                                Text {
                                    text: fc.dialogTitle
                                    color: "#f2ede6"
                                    font.family: fc.uiFont
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    Layout.maximumWidth: 260
                                }

                                // Mode badge
                                Rectangle {
                                    visible: fc.multiple || fc.mode === "save" || fc.directoryOnly
                                    radius: 5
                                    color: "#18FFFFFF"
                                    implicitWidth: modeLbl.implicitWidth + 12
                                    implicitHeight: 20

                                    Text {
                                        id: modeLbl
                                        anchors.centerIn: parent
                                        text: fc.mode === "save" ? "SAVE" : (fc.directoryOnly ? "FOLDER" : "MULTI")
                                        color: "#a1a1aa"
                                        font.family: fc.monoFont
                                        font.pixelSize: 9
                                        font.bold: true
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                // Search filter box
                                Rectangle {
                                    Layout.preferredWidth: 220
                                    Layout.preferredHeight: 32
                                    radius: 8
                                    color: "#14FFFFFF"
                                    border.width: 1
                                    border.color: searchInput.activeFocus ? fc.accentColor : "#16FFFFFF"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 8
                                        spacing: 6

                                        Text {
                                            text: "󰍉"
                                            color: "#71717a"
                                            font.family: fc.iconFont
                                            font.pixelSize: 13
                                        }

                                        TextInput {
                                            id: searchInput
                                            Layout.fillWidth: true
                                            color: "#f2ede6"
                                            selectionColor: fc.accentColor
                                            selectedTextColor: fc.fgOnAccent
                                            font.family: fc.uiFont
                                            font.pixelSize: 12
                                            clip: true
                                            selectByMouse: true
                                            Component.onCompleted: text = fc.searchQuery
                                            Connections {
                                                target: fc
                                                function onSearchQueryChanged() {
                                                    if (searchInput.text !== fc.searchQuery)
                                                        searchInput.text = fc.searchQuery;
                                                }
                                            }
                                            onTextChanged: {
                                                if (fc.searchQuery !== text) {
                                                    fc.searchQuery = text;
                                                    fc.activeIndex = fc.filteredEntries.length > 0 ? 0 : -1;
                                                }
                                            }
                                            Keys.onDownPressed: {
                                                fcStage.forceActiveFocus();
                                                if (fc.filteredEntries.length > 0)
                                                    fc.selectIndex(0, Qt.NoModifier);
                                            }
                                            Keys.onReturnPressed: {
                                                if (fc.filteredEntries.length > 0)
                                                    fc.activateIndex(Math.max(0, fc.activeIndex));
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: searchInput.text === ""
                                                text: "Filter…"
                                                color: "#63636c"
                                                font.family: fc.uiFont
                                                font.pixelSize: 12
                                            }
                                        }

                                        Text {
                                            visible: fc.searchQuery !== ""
                                            text: "✕"
                                            color: "#8a8a93"
                                            font.pixelSize: 11
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: fc.searchQuery = ""
                                            }
                                        }
                                    }
                                }

                                // Toolbar icon buttons
                                Repeater {
                                    model: [
                                        { id: "hidden",  icon: fc.showHidden ? "󰈈" : "󰈉", active: fc.showHidden,    tip: "Toggle hidden (Ctrl+H)" },
                                        { id: "newdir",  icon: "󰝰", active: fc.newFolderMode, tip: "New folder (Ctrl+Shift+N)" },
                                        { id: "view",    icon: fc.gridView ? "󰕬" : "󰕰", active: false, tip: fc.gridView ? "Switch to list view" : "Switch to grid view" },
                                        { id: "preview", icon: "󰋽", active: fc.showPreview,   tip: "Toggle preview pane" }
                                    ]

                                    delegate: Rectangle {
                                        id: fcTbBtn
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32
                                        radius: 8
                                        color: modelData.active ? Qt.rgba(fc.accentColor.r, fc.accentColor.g, fc.accentColor.b, 0.16)
                                                                : (tbMa.containsMouse ? "#1CFFFFFF" : "#0DFFFFFF")
                                        border.width: 1
                                        border.color: modelData.active ? Qt.rgba(fc.accentColor.r, fc.accentColor.g, fc.accentColor.b, 0.55) : "transparent"

                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.icon
                                            color: modelData.active ? fc.accentColor : (tbMa.containsMouse ? "#f2ede6" : "#9a9aa4")
                                            font.family: fc.iconFont
                                            font.pixelSize: 15
                                        }

                                        MouseArea {
                                            id: tbMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: fc.showTip(fcTbBtn, fcStage, modelData.tip)
                                            onExited: fc.hideTip()
                                            onClicked: {
                                                fc.hideTip();
                                                if (modelData.id === "hidden") {
                                                    fc.showHidden = !fc.showHidden;
                                                    fc.refreshDir();
                                                } else if (modelData.id === "newdir") {
                                                    fc.newFolderMode = !fc.newFolderMode;
                                                    if (fc.newFolderMode) {
                                                        newFolderInput.text = "";
                                                        newFolderInput.forceActiveFocus();
                                                    }
                                                } else if (modelData.id === "view") {
                                                    fc.gridView = !fc.gridView;
                                                } else if (modelData.id === "preview") {
                                                    fc.showPreview = !fc.showPreview;
                                                }
                                            }
                                        }
                                    }
                                }

                                // Close button
                                Rectangle {
                                    id: fcCloseBtn
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: 8
                                    color: closeMa.containsMouse ? "#30dc2626" : "#0DFFFFFF"

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰅖"
                                        color: closeMa.containsMouse ? "#f87171" : "#9a9aa4"
                                        font.family: fc.iconFont
                                        font.pixelSize: 15
                                    }

                                    MouseArea {
                                        id: closeMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: fc.showTip(fcCloseBtn, fcStage, "Cancel (Esc)")
                                        onExited: fc.hideTip()
                                        onClicked: fc.cancel()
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
                            Layout.preferredHeight: 42
                            color: "#FF0E0E13"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 14
                                spacing: 6

                                // Back / Forward / Up
                                Rectangle {
                                    id: fcBackBtn
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 28
                                    radius: 7
                                    color: backMa.containsMouse && fc.backStack.length > 0 ? "#1CFFFFFF" : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰁍"
                                        color: fc.backStack.length > 0 ? "#d4d4d8" : "#44444d"
                                        font.family: fc.iconFont
                                        font.pixelSize: 14
                                    }
                                    MouseArea {
                                        id: backMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: fc.backStack.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onEntered: fc.showTip(fcBackBtn, fcStage, "Back (Alt+Left)")
                                        onExited: fc.hideTip()
                                        onClicked: fc.goBack()
                                    }
                                }

                                Rectangle {
                                    id: fcFwdBtn
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 28
                                    radius: 7
                                    color: fwdMa.containsMouse && fc.forwardStack.length > 0 ? "#1CFFFFFF" : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰁔"
                                        color: fc.forwardStack.length > 0 ? "#d4d4d8" : "#44444d"
                                        font.family: fc.iconFont
                                        font.pixelSize: 14
                                    }
                                    MouseArea {
                                        id: fwdMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: fc.forwardStack.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onEntered: fc.showTip(fcFwdBtn, fcStage, "Forward (Alt+Right)")
                                        onExited: fc.hideTip()
                                        onClicked: fc.goForward()
                                    }
                                }

                                Rectangle {
                                    id: fcUpBtn
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 28
                                    radius: 7
                                    color: upMa.containsMouse && fc.parentDir !== "" ? "#1CFFFFFF" : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰁝"
                                        color: fc.parentDir !== "" ? "#d4d4d8" : "#44444d"
                                        font.family: fc.iconFont
                                        font.pixelSize: 14
                                    }
                                    MouseArea {
                                        id: upMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: fc.parentDir !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onEntered: fc.showTip(fcUpBtn, fcStage, "Parent folder (Alt+Up)")
                                        onExited: fc.hideTip()
                                        onClicked: fc.goUp()
                                    }
                                }

                                // Breadcrumb strip OR Path TextInput
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 30
                                    radius: 7
                                    color: "#0DFFFFFF"
                                    border.width: 1
                                    border.color: fc.pathEditMode ? fc.accentColor : "#12FFFFFF"
                                    clip: true

                                    // Breadcrumbs view
                                    Flickable {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 30
                                        visible: !fc.pathEditMode
                                        contentWidth: crumbRow.implicitWidth
                                        contentHeight: height
                                        clip: true
                                        interactive: contentWidth > width

                                        Row {
                                            id: crumbRow
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 2

                                            Repeater {
                                                model: fc.breadcrumbs

                                                delegate: Row {
                                                    spacing: 2
                                                    anchors.verticalCenter: parent.verticalCenter

                                                    Text {
                                                        visible: index > 0
                                                        text: "›"
                                                        color: "#52525b"
                                                        font.family: fc.uiFont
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
                                                            color: index === fc.breadcrumbs.length - 1 ? "#f2ede6" : "#9a9aa4"
                                                            font.family: fc.uiFont
                                                            font.pixelSize: 12
                                                            font.weight: index === fc.breadcrumbs.length - 1 ? Font.Medium : Font.Normal
                                                        }

                                                        MouseArea {
                                                            id: cMa
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: fc.navigateTo(modelData.path, true)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Edit path icon button on right
                                    Rectangle {
                                        id: fcPeBtn
                                        visible: !fc.pathEditMode
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.rightMargin: 4
                                        width: 22
                                        height: 22
                                        radius: 5
                                        color: peMa.containsMouse ? "#1EFFFFFF" : "transparent"

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰏫"
                                            color: peMa.containsMouse ? "#f2ede6" : "#6c6c76"
                                            font.family: fc.iconFont
                                            font.pixelSize: 12
                                        }

                                        MouseArea {
                                            id: peMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: fc.showTip(fcPeBtn, fcStage, "Edit path directly (Ctrl+L)")
                                            onExited: fc.hideTip()
                                            onClicked: {
                                                fc.hideTip();
                                                fc.pathEditMode = true;
                                                pathEditInput.text = fc.currentDir;
                                                pathEditInput.forceActiveFocus();
                                                pathEditInput.selectAll();
                                            }
                                        }
                                    }

                                    // Direct path editor
                                    TextInput {
                                        id: pathEditInput
                                        visible: fc.pathEditMode
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: "#f2ede6"
                                        selectionColor: fc.accentColor
                                        selectedTextColor: fc.fgOnAccent
                                        font.family: fc.monoFont
                                        font.pixelSize: 12
                                        clip: true
                                        selectByMouse: true

                                        Keys.onReturnPressed: {
                                            fc.pathEditMode = false;
                                            fc.navigateTo(text.trim(), true);
                                            fcStage.forceActiveFocus();
                                        }
                                        Keys.onEscapePressed: {
                                            fc.pathEditMode = false;
                                            fcStage.forceActiveFocus();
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

                        // ── INLINE NEW FOLDER BAR (when toggled) ──
                        Rectangle {
                            visible: fc.newFolderMode
                            Layout.fillWidth: true
                            Layout.preferredHeight: 40
                            color: "#FF14141B"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 10

                                Text {
                                    text: "󰝰  New folder:"
                                    color: fc.accentColor
                                    font.family: fc.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 28
                                    radius: 6
                                    color: "#14FFFFFF"
                                    border.width: 1
                                    border.color: fc.accentColor

                                    TextInput {
                                        id: newFolderInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: "#f2ede6"
                                        selectionColor: fc.accentColor
                                        selectedTextColor: fc.fgOnAccent
                                        font.family: fc.uiFont
                                        font.pixelSize: 12
                                        clip: true
                                        selectByMouse: true

                                        Keys.onReturnPressed: fc.createFolder(text)
                                        Keys.onEscapePressed: {
                                            fc.newFolderMode = false;
                                            fcStage.forceActiveFocus();
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 74
                                    Layout.preferredHeight: 28
                                    radius: 6
                                    color: fc.accentColor

                                    Text {
                                        anchors.centerIn: parent
                                        text: "Create"
                                        color: fc.fgOnAccent
                                        font.family: fc.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: fc.createFolder(newFolderInput.text)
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

                        // ── MAIN 3-PANE BODY ──
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 0

                            // LEFT SIDEBAR: PLACES
                            Rectangle {
                                Layout.preferredWidth: 184
                                Layout.fillHeight: true
                                color: "#FF0E0E13"

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    spacing: 4

                                    Text {
                                        text: "PLACES"
                                        color: "#63636c"
                                        font.family: fc.monoFont
                                        font.pixelSize: 10
                                        font.bold: true
                                        Layout.leftMargin: 8
                                        Layout.bottomMargin: 4
                                    }

                                    ListView {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        model: fc.places
                                        spacing: 2
                                        clip: true

                                        delegate: Rectangle {
                                            width: ListView.view.width
                                            height: 32
                                            radius: 8
                                            readonly property bool active: fc.currentDir === modelData.path
                                            color: active ? Qt.rgba(fc.accentColor.r, fc.accentColor.g, fc.accentColor.b, 0.18)
                                                          : (pMa.containsMouse ? "#14FFFFFF" : "transparent")
                                            border.width: active ? 1 : 0
                                            border.color: Qt.rgba(fc.accentColor.r, fc.accentColor.g, fc.accentColor.b, 0.45)

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 10
                                                spacing: 10

                                                Text {
                                                    text: modelData.icon
                                                    color: active ? fc.accentColor : "#8a8a93"
                                                    font.family: fc.iconFont
                                                    font.pixelSize: 14
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.label
                                                    color: active ? "#f2ede6" : "#b4b4bd"
                                                    font.family: fc.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: active ? Font.Medium : Font.Normal
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            MouseArea {
                                                id: pMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: fc.navigateTo(modelData.path, true)
                                            }
                                        }
                                    }

                                    // DEVICES (USB / MTP phones)
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 8
                                        Layout.rightMargin: 4
                                        Layout.topMargin: 6
                                        visible: fc.devices.length > 0

                                        Text {
                                            text: "DEVICES"
                                            color: "#63636c"
                                            font.family: fc.monoFont
                                            font.pixelSize: 10
                                            font.bold: true
                                            Layout.fillWidth: true
                                        }

                                        Text {
                                            text: "󰑐"
                                            color: "#63636c"
                                            font.family: fc.iconFont
                                            font.pixelSize: 12
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: fc.loadPlaces()
                                            }
                                        }
                                    }

                                    Repeater {
                                        model: fc.devices

                                        delegate: Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 32
                                            radius: 8
                                            readonly property bool active: modelData.path !== "" && fc.currentDir.indexOf(modelData.path) === 0
                                            color: active ? Qt.rgba(fc.accentColor.r, fc.accentColor.g, fc.accentColor.b, 0.18)
                                                          : (dMa.containsMouse ? "#14FFFFFF" : "transparent")
                                            border.width: active ? 1 : 0
                                            border.color: Qt.rgba(fc.accentColor.r, fc.accentColor.g, fc.accentColor.b, 0.45)

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 6
                                                spacing: 8

                                                Text {
                                                    text: modelData.icon
                                                    color: active ? fc.accentColor : (modelData.mounted ? "#8fb596" : "#8a8a93")
                                                    font.family: fc.iconFont
                                                    font.pixelSize: 14
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.label
                                                    color: active ? "#f2ede6" : "#b4b4bd"
                                                    font.family: fc.uiFont
                                                    font.pixelSize: 12
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    visible: modelData.mounted && modelData.canUnmount
                                                    text: "󰐥"
                                                    color: ejMa.containsMouse ? "#f87171" : "#63636c"
                                                    font.family: fc.iconFont
                                                    font.pixelSize: 12
                                                    MouseArea {
                                                        id: ejMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: function(ev) {
                                                            ev.accepted = true;
                                                            fc.unmountDevice(modelData);
                                                        }
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                id: dMa
                                                anchors.fill: parent
                                                anchors.rightMargin: (modelData.mounted && modelData.canUnmount) ? 24 : 0
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: fc.openDevice(modelData)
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

                            // CENTER FILE LIST / GRID PANE
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                ColumnLayout {
                                    anchors.fill: parent
                                    spacing: 0

                                    // Column header (List mode) — fixed right columns prevent any clipping
                                    Rectangle {
                                        visible: !fc.gridView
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
                                                    text: "Name" + (fc.sortBy === "name" ? (fc.sortDesc ? " ↓" : " ↑") : "")
                                                    color: fc.sortBy === "name" ? "#e4e4e7" : "#71717a"
                                                    font.family: fc.uiFont
                                                    font.pixelSize: 11
                                                    font.weight: Font.Medium
                                                }
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: fc.toggleSort("name")
                                                }
                                            }

                                            Item {
                                                Layout.preferredWidth: 76
                                                Layout.fillHeight: true
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    anchors.right: parent.right
                                                    text: "Size" + (fc.sortBy === "size" ? (fc.sortDesc ? " ↓" : " ↑") : "")
                                                    color: fc.sortBy === "size" ? "#e4e4e7" : "#71717a"
                                                    font.family: fc.uiFont
                                                    font.pixelSize: 11
                                                    font.weight: Font.Medium
                                                }
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: fc.toggleSort("size")
                                                }
                                            }

                                            Item {
                                                Layout.preferredWidth: 112
                                                Layout.fillHeight: true
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    anchors.right: parent.right
                                                    text: "Modified" + (fc.sortBy === "mtime" ? (fc.sortDesc ? " ↓" : " ↑") : "")
                                                    color: fc.sortBy === "mtime" ? "#e4e4e7" : "#71717a"
                                                    font.family: fc.uiFont
                                                    font.pixelSize: 11
                                                    font.weight: Font.Medium
                                                }
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: fc.toggleSort("mtime")
                                                }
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
                                        visible: fc.filteredEntries.length === 0
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        Column {
                                            anchors.centerIn: parent
                                            spacing: 8

                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: fc.errorMsg !== "" ? "󰀦" : "󰉖"
                                                color: "#4a4a55"
                                                font.family: fc.iconFont
                                                font.pixelSize: 32
                                            }

                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: fc.errorMsg !== "" ? fc.errorMsg : (fc.searchQuery !== "" ? "No matching files" : "Empty folder")
                                                color: "#71717a"
                                                font.family: fc.uiFont
                                                font.pixelSize: 13
                                            }
                                        }
                                    }

                                    // LIST VIEW
                                    ListView {
                                        id: fileList
                                        visible: !fc.gridView && fc.filteredEntries.length > 0
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        model: fc.filteredEntries
                                        clip: true
                                        boundsBehavior: Flickable.StopAtBounds
                                        topMargin: 4
                                        bottomMargin: 4

                                        SlimScrollBar { target: fileList }

                                        delegate: Rectangle {
                                            width: fileList.width
                                            height: 34
                                            readonly property bool isSel: fc.isPathSelected(modelData.path)
                                            readonly property bool isAct: index === fc.activeIndex
                                            color: isSel ? Qt.rgba(fc.accentColor.r, fc.accentColor.g, fc.accentColor.b, 0.20)
                                                         : (isAct ? "#14FFFFFF" : (rowMa.containsMouse ? "#0DFFFFFF" : "transparent"))

                                            // Subtle left bar for selected items
                                            Rectangle {
                                                visible: isSel
                                                anchors.left: parent.left
                                                anchors.top: parent.top
                                                anchors.bottom: parent.bottom
                                                width: 2
                                                color: fc.accentColor
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 14
                                                anchors.rightMargin: 16
                                                spacing: 10

                                                Text {
                                                    text: fc.iconForEntry(modelData)
                                                    color: fc.iconColorForEntry(modelData)
                                                    font.family: fc.iconFont
                                                    font.pixelSize: 15
                                                    Layout.preferredWidth: 18
                                                    horizontalAlignment: Text.AlignHCenter
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.name
                                                    color: isSel || isAct ? "#f5f5f7" : (modelData.isDir ? "#e4e4e7" : "#c8c8d0")
                                                    font.family: fc.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: modelData.isDir ? Font.Medium : Font.Normal
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    Layout.preferredWidth: 76
                                                    text: modelData.sizeStr
                                                    color: "#767680"
                                                    font.family: fc.monoFont
                                                    font.pixelSize: 11
                                                    horizontalAlignment: Text.AlignRight
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    Layout.preferredWidth: 112
                                                    text: modelData.mtimeStr
                                                    color: "#767680"
                                                    font.family: fc.monoFont
                                                    font.pixelSize: 11
                                                    horizontalAlignment: Text.AlignRight
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            MouseArea {
                                                id: rowMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: function(ev) {
                                                    fcStage.forceActiveFocus();
                                                    fc.selectIndex(index, ev.modifiers);
                                                }
                                                onDoubleClicked: {
                                                    fc.activateIndex(index);
                                                }
                                            }
                                        }
                                    }

                                    // GRID THUMBNAIL VIEW
                                    GridView {
                                        id: gridList
                                        visible: fc.gridView && fc.filteredEntries.length > 0
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        Layout.margins: 10
                                        model: fc.filteredEntries
                                        clip: true
                                        cellWidth: Math.max(128, Math.floor(width / Math.max(2, Math.floor(width / 142))))
                                        cellHeight: 142
                                        boundsBehavior: Flickable.StopAtBounds

                                        SlimScrollBar { target: gridList }

                                        delegate: Item {
                                            width: gridList.cellWidth
                                            height: gridList.cellHeight

                                            readonly property bool isSel: fc.isPathSelected(modelData.path)
                                            readonly property bool isAct: index === fc.activeIndex

                                            Rectangle {
                                                anchors.fill: parent
                                                anchors.margins: 5
                                                radius: 10
                                                color: isSel ? Qt.rgba(fc.accentColor.r, fc.accentColor.g, fc.accentColor.b, 0.16)
                                                             : (isAct ? "#12FFFFFF" : (gMa.containsMouse ? "#0DFFFFFF" : "transparent"))
                                                border.width: 1
                                                border.color: isSel ? Qt.rgba(fc.accentColor.r, fc.accentColor.g, fc.accentColor.b, 0.65)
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
                                                            source: modelData.isImage ? fc.toFileUrl(modelData.path) : ""
                                                            fillMode: Image.PreserveAspectFit
                                                            asynchronous: true
                                                            cache: false
                                                            sourceSize: Qt.size(160, 120)
                                                        }

                                                        Text {
                                                            visible: !modelData.isImage
                                                            anchors.centerIn: parent
                                                            text: fc.iconForEntry(modelData)
                                                            color: modelData.isDir
                                                                   ? Qt.rgba(fc.accentColor.r, fc.accentColor.g, fc.accentColor.b, 0.85)
                                                                   : fc.iconColorForEntry(modelData)
                                                            font.family: fc.iconFont
                                                            font.pixelSize: 38
                                                        }
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        Layout.preferredHeight: 32
                                                        text: modelData.name
                                                        color: isSel ? "#f5f5f7" : "#d4d4d8"
                                                        font.family: fc.uiFont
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
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: function(ev) {
                                                        fcStage.forceActiveFocus();
                                                        fc.selectIndex(index, ev.modifiers);
                                                    }
                                                    onDoubleClicked: fc.activateIndex(index)
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // RIGHT PREVIEW PANE
                            Rectangle {
                                visible: fc.showPreview
                                Layout.preferredWidth: 236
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
                                    visible: fc.activeEntry !== null

                                    // Preview box
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 196
                                        radius: 10
                                        color: "#FF09090D"
                                        border.width: 1
                                        border.color: "#14FFFFFF"
                                        clip: true

                                        Image {
                                            visible: fc.activeEntry && fc.activeEntry.isImage
                                            anchors.fill: parent
                                            anchors.margins: 6
                                            source: (fc.activeEntry && fc.activeEntry.isImage) ? fc.toFileUrl(fc.activeEntry.path) : ""
                                            fillMode: Image.PreserveAspectFit
                                            asynchronous: true
                                            cache: false
                                            sourceSize: Qt.size(400, 400)
                                        }

                                        Text {
                                            visible: fc.activeEntry && !fc.activeEntry.isImage && fc.previewText !== ""
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            text: fc.previewText
                                            color: "#a1a1aa"
                                            font.family: fc.monoFont
                                            font.pixelSize: 10
                                            wrapMode: Text.WrapAnywhere
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            visible: fc.activeEntry && !fc.activeEntry.isImage && fc.previewText === ""
                                            anchors.centerIn: parent
                                            text: fc.iconForEntry(fc.activeEntry)
                                            color: fc.iconColorForEntry(fc.activeEntry)
                                            font.family: fc.iconFont
                                            font.pixelSize: 48
                                        }
                                    }

                                    // Metadata
                                    Text {
                                        Layout.fillWidth: true
                                        text: fc.activeEntry ? fc.activeEntry.name : ""
                                        color: "#f2ede6"
                                        font.family: fc.uiFont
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
                                            Text { text: "Type"; color: "#63636c"; font.family: fc.uiFont; font.pixelSize: 11; Layout.fillWidth: true }
                                            Text {
                                                text: fc.activeEntry ? (fc.activeEntry.isDir ? "Folder" : (fc.activeEntry.ext ? fc.activeEntry.ext.toUpperCase() : "File")) : ""
                                                color: "#c4c4cc"
                                                font.family: fc.monoFont
                                                font.pixelSize: 11
                                            }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text { text: "Size"; color: "#63636c"; font.family: fc.uiFont; font.pixelSize: 11; Layout.fillWidth: true }
                                            Text {
                                                text: fc.activeEntry ? fc.activeEntry.sizeStr : ""
                                                color: "#c4c4cc"
                                                font.family: fc.monoFont
                                                font.pixelSize: 11
                                            }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text { text: "Modified"; color: "#63636c"; font.family: fc.uiFont; font.pixelSize: 11; Layout.fillWidth: true }
                                            Text {
                                                text: fc.activeEntry ? fc.activeEntry.mtimeStr : ""
                                                color: "#c4c4cc"
                                                font.family: fc.monoFont
                                                font.pixelSize: 11
                                            }
                                        }
                                    }

                                    Item { Layout.fillHeight: true }
                                }
                            }
                        }

                        // ── BOTTOM ACTION BAR ──
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 58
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
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 10

                                // Save filename input (in Save mode)
                                Rectangle {
                                    visible: fc.mode === "save"
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 34
                                    radius: 8
                                    color: "#14FFFFFF"
                                    border.width: 1
                                    border.color: saveNameInput.activeFocus ? fc.accentColor : "#1EFFFFFF"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 8

                                        Text {
                                            text: "Name:"
                                            color: "#71717a"
                                            font.family: fc.uiFont
                                            font.pixelSize: 12
                                        }

                                        TextInput {
                                            id: saveNameInput
                                            Layout.fillWidth: true
                                            color: "#f2ede6"
                                            selectionColor: fc.accentColor
                                            selectedTextColor: fc.fgOnAccent
                                            font.family: fc.uiFont
                                            font.pixelSize: 13
                                            clip: true
                                            selectByMouse: true
                                            Component.onCompleted: text = fc.saveName
                                            Connections {
                                                target: fc
                                                function onSaveNameChanged() {
                                                    if (saveNameInput.text !== fc.saveName)
                                                        saveNameInput.text = fc.saveName;
                                                }
                                            }
                                            onTextChanged: if (fc.saveName !== text) fc.saveName = text
                                            Keys.onReturnPressed: fc.confirm()
                                            Keys.onEnterPressed: fc.confirm()
                                        }

                                        Text {
                                            visible: fc.saveTargetExists
                                            text: "exists — will overwrite"
                                            color: "#eab308"
                                            font.family: fc.monoFont
                                            font.pixelSize: 10
                                        }
                                    }
                                }

                                // Selection status (in Open / Folder mode)
                                Text {
                                    visible: fc.mode !== "save"
                                    Layout.fillWidth: true
                                    color: "#9a9aa4"
                                    font.family: fc.uiFont
                                    font.pixelSize: 12
                                    elide: Text.ElideMiddle
                                    text: {
                                        if (fc.mode === "folder" || fc.mode === "save_files")
                                            return "Target: " + (fc.selectedPaths.length === 1 ? fc.selectedPaths[0] : fc.currentDir);
                                        if (fc.selectedPaths.length === 0)
                                            return fc.filteredEntries.length + " items";
                                        if (fc.selectedPaths.length === 1)
                                            return fc.selectedPaths[0].split("/").pop();
                                        return fc.selectedPaths.length + " files selected";
                                    }
                                }

                                // Portal filter switcher pill (if filters provided)
                                Rectangle {
                                    visible: fc.filters.length > 0
                                    Layout.preferredHeight: 34
                                    Layout.preferredWidth: Math.min(200, filterLbl.implicitWidth + 24)
                                    radius: 8
                                    color: filtMa.containsMouse ? "#1CFFFFFF" : "#10FFFFFF"
                                    border.width: 1
                                    border.color: "#18FFFFFF"

                                    Text {
                                        id: filterLbl
                                        anchors.centerIn: parent
                                        width: parent.width - 16
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        text: fc.currentFilterIdx >= 0 && fc.currentFilterIdx < fc.filters.length
                                              ? fc.filters[fc.currentFilterIdx].label
                                              : "All files"
                                        color: "#c4c4cc"
                                        font.family: fc.uiFont
                                        font.pixelSize: 12
                                    }

                                    MouseArea {
                                        id: filtMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: fc.cycleFilter()
                                    }
                                }

                                // Cancel button
                                Rectangle {
                                    Layout.preferredWidth: 84
                                    Layout.preferredHeight: 34
                                    radius: 8
                                    color: cancelMa.containsMouse ? "#1EFFFFFF" : "#10FFFFFF"
                                    border.width: 1
                                    border.color: "#18FFFFFF"

                                    Text {
                                        anchors.centerIn: parent
                                        text: "Cancel"
                                        color: "#d4d4d8"
                                        font.family: fc.uiFont
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                    }

                                    MouseArea {
                                        id: cancelMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: fc.cancel()
                                    }
                                }

                                // Primary Confirm button
                                Rectangle {
                                    Layout.preferredWidth: Math.max(96, okLbl.implicitWidth + 28)
                                    Layout.preferredHeight: 34
                                    radius: 8
                                    color: fc.canConfirm
                                           ? (okMa.containsMouse
                                              ? (fc.accentColor.hslLightness > 0.7 ? Qt.darker(fc.accentColor, 1.12) : Qt.lighter(fc.accentColor, 1.12))
                                              : fc.accentColor)
                                           : "#18FFFFFF"

                                    Text {
                                        id: okLbl
                                        anchors.centerIn: parent
                                        text: fc.acceptLabel
                                        color: fc.canConfirm ? fc.fgOnAccent : "#63636c"
                                        font.family: fc.uiFont
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                    }

                                    MouseArea {
                                        id: okMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: fc.canConfirm ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: fc.confirm()
                                    }
                                }
                            }
                        }
                    }
                }

                // ── GLOBAL FLOATING TOOLTIP ──
                Rectangle {
                    visible: fc.tipText !== ""
                    width: fcGlobalTipTxt.implicitWidth + 16
                    height: 24
                    x: Math.max(8, Math.min(fc.tipAnchorX - width / 2, fcStage.width - width - 8))
                    y: Math.max(8, Math.min(fc.tipAnchorY, fcStage.height - height - 8))
                    radius: 6
                    color: "#FF181822"
                    border.width: 1
                    border.color: "#2CFFFFFF"
                    z: 95

                    Text {
                        id: fcGlobalTipTxt
                        anchors.centerIn: parent
                        text: fc.tipText
                        color: "#f2ede6"
                        font.family: fc.uiFont
                        font.pixelSize: 11
                    }
                }
            }
        }
    }
}
