import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

Item {
    id: sp

    property string themeId: "sumi-ink"
    property color accentColor: "#dc2626"
    property color fgOnAccent: "#ffffff"
    property color borderColor: "#1FFFFFFF"
    property int panelRadius: 14

    property bool open: false
    property string filterKind: "all" // all | pinned | auto
    property var snapshots: []
    property var filteredSnapshots: []
    property int selectedIndex: 0
    property var selectedSnap: (selectedIndex >= 0 && selectedIndex < filteredSnapshots.length) ? filteredSnapshots[selectedIndex] : null

    property var selectedWorkspaces: ({})
    property var expandedWorkspaces: ({})
    property bool skipRunning: true
    property bool offsetWorkspaces: false
    property bool switchSession: false   // close current windows before restoring (project switch)
    property bool saveFirst: true        // with switchSession: snapshot current session first
    property bool autosaveEnabled: false
    property bool shutdownSaveEnabled: false

    property bool saveMode: false
    property var liveWorkspaces: []
    property bool liveLoading: false
    property var saveWsSelection: ({})
    property string saveNameInput: ""

    property bool renameMode: false
    property string renameInput: ""
    property string confirmDeleteId: ""
    property string statusMsg: ""

    // Hover tooltip (same feel as FocusPanel)
    property string tipText: ""
    property real tipAnchorX: 0
    property real tipAnchorY: 0

    function showTip(item, rootItem, text) {
        if (!item || !rootItem || !text) { sp.tipText = ""; return; }
        var p = item.mapToItem(rootItem, item.width / 2, item.height + 6);
        sp.tipAnchorX = p.x;
        sp.tipAnchorY = p.y;
        sp.tipText = text;
    }

    function hideTip() { sp.tipText = ""; }

    readonly property string uiFont: "Inter"
    readonly property string monoFont: "JetBrainsMono Nerd Font"
    readonly property string scriptPath: "$HOME/.config/personal_scripts/session-manager.py"

    readonly property int cardRadius: themeId === "sumi-ink" ? 4 : Math.min(panelRadius, 14)
    readonly property int innerRadius: themeId === "sumi-ink" ? 3 : 8

    readonly property color surfaceBg: {
        if (themeId === "sumi-ink") return "#F80A0A0D";
        if (themeId === "kintsugi") return "#F80B0B0F";
        if (themeId === "nordic") return "#F80F131A";
        if (themeId === "matcha") return "#F8101613";
        if (themeId === "terracotta") return "#F8140F0C";
        if (themeId === "yozakura") return "#F80F0B12";
        return "#F80B0B0E";
    }

    readonly property color railBg: {
        if (themeId === "sumi-ink") return "#FF070709";
        if (themeId === "kintsugi") return "#FF08080C";
        if (themeId === "nordic") return "#FF0C1016";
        if (themeId === "matcha") return "#FF0C110E";
        if (themeId === "terracotta") return "#FF0F0B09";
        if (themeId === "yozakura") return "#FF0B080E";
        return "#FF08080B";
    }

    function appIconUrl(appClass) {
        if (!appClass) return "";
        // Custom kitty classes (session-manager kitty-ws-N, scratchpads) -> kitty icon
        appClass = /^(kitty-ws-.+|kitty-session.*|floating-kitty|cliamp-scratchpad|bluetui-window|nmtui-window|tty-clock-window)$/i.test(appClass) ? "kitty" : appClass;
        try {
            var entry = DesktopEntries.heuristicLookup(appClass);
            if (entry && entry.icon) {
                var p = Quickshell.iconPath(entry.icon, true);
                if (p) return p;
            }
            return Quickshell.iconPath(String(appClass).toLowerCase(), true) || "";
        } catch (e) {
            return "";
        }
    }

    function wsIconClasses(ws) {
        var list = [];
        if (ws.kitty_count > 0) list.push("kitty");
        if (ws.gui_apps) {
            for (var i = 0; i < ws.gui_apps.length && list.length < 4; i++)
                list.push(ws.gui_apps[i]);
        }
        return list;
    }

    function toggle() {
        if (sp.open) {
            close();
        } else {
            sp.saveMode = false;
            sp.renameMode = false;
            sp.confirmDeleteId = "";
            sp.statusMsg = "";
            sp.tipText = "";
            sp.open = true;
            refreshList();
            checkAutosaveState();
            checkShutdownSaveState();
        }
    }

    function openPanel() {
        if (!sp.open) toggle();
        else refreshList();
    }

    function close() {
        sp.open = false;
        sp.saveMode = false;
        sp.renameMode = false;
        sp.confirmDeleteId = "";
        sp.tipText = "";
    }

    function quickSave() {
        quickSaveProc.running = false;
        quickSaveProc.command = ["sh", "-c", "python3 " + sp.scriptPath + " save --kind manual --notify"];
        quickSaveProc.running = true;
    }

    function applyFilter() {
        var out = [];
        for (var i = 0; i < sp.snapshots.length; i++) {
            var s = sp.snapshots[i];
            if (sp.filterKind === "pinned" && !s.pinned) continue;
            if (sp.filterKind === "auto" && s.kind === "manual") continue;
            out.push(s);
        }
        sp.filteredSnapshots = out;
        if (sp.selectedIndex >= out.length) sp.selectedIndex = Math.max(0, out.length - 1);
        resetWorkspaceSelection();
    }

    function selectSnapshot(idx) {
        if (idx < 0 || idx >= sp.filteredSnapshots.length) return;
        sp.selectedIndex = idx;
        sp.renameMode = false;
        sp.confirmDeleteId = "";
        sp.expandedWorkspaces = {};
        resetWorkspaceSelection();
    }

    function resetWorkspaceSelection() {
        var map = {};
        var snap = sp.selectedSnap;
        if (snap && snap.summary && snap.summary.workspace_ids) {
            for (var i = 0; i < snap.summary.workspace_ids.length; i++)
                map[String(snap.summary.workspace_ids[i])] = true;
        }
        sp.selectedWorkspaces = map;
    }

    function toggleWs(wsId) {
        var next = Object.assign({}, sp.selectedWorkspaces);
        var key = String(wsId);
        next[key] = !next[key];
        sp.selectedWorkspaces = next;
    }

    function toggleExpandWs(wsId) {
        var next = Object.assign({}, sp.expandedWorkspaces);
        var key = String(wsId);
        next[key] = !next[key];
        sp.expandedWorkspaces = next;
    }

    function setAllWs(state) {
        var next = {};
        var snap = sp.selectedSnap;
        if (snap && snap.summary && snap.summary.workspace_ids) {
            for (var i = 0; i < snap.summary.workspace_ids.length; i++)
                next[String(snap.summary.workspace_ids[i])] = state;
        }
        sp.selectedWorkspaces = next;
    }

    function chosenWorkspaceIds() {
        var out = [];
        var snap = sp.selectedSnap;
        if (!snap || !snap.summary || !snap.summary.workspace_ids) return out;
        for (var i = 0; i < snap.summary.workspace_ids.length; i++) {
            if (sp.selectedWorkspaces[String(snap.summary.workspace_ids[i])])
                out.push(snap.summary.workspace_ids[i]);
        }
        return out;
    }

    // Inspector rows serve both modes: snapshot restore picks, or live save picks.
    function isWsChecked(wsId) {
        return sp.saveMode ? Boolean(sp.saveWsSelection[String(wsId)])
                           : Boolean(sp.selectedWorkspaces[String(wsId)]);
    }
    function toggleAnyWs(wsId) {
        if (sp.saveMode) sp.toggleSaveWs(wsId); else sp.toggleWs(wsId);
    }

    function toggleSaveWs(wsId) {
        var next = Object.assign({}, sp.saveWsSelection);
        var key = String(wsId);
        next[key] = !next[key];
        sp.saveWsSelection = next;
    }

    function openSaveDrawer() {
        sp.hideTip();
        sp.saveMode = !sp.saveMode;
        if (sp.saveMode) {
            sp.saveNameInput = "";
            loadLiveWorkspaces();
        }
    }

    function formatWsHeadline(ws) {
        var parts = [];
        if (ws.kitty_count > 0) {
            var k = ws.kitty_count + " kitty";
            if (ws.tab_count && ws.tab_count > ws.kitty_count)
                k += " · " + ws.tab_count + " tabs";
            parts.push(k);
        }
        if (ws.gui_apps && ws.gui_apps.length > 0)
            parts.push(ws.gui_apps.join(", "));
        return parts.join(" · ") || "empty";
    }

    function formatWsSubline(ws) {
        var bits = [];
        if (ws.vim_files && ws.vim_files.length > 0) {
            var names = ws.vim_files.map(function(f) { return f.split("/").pop(); }).slice(0, 2);
            var extra = ws.vim_files.length > 2 ? (" +" + (ws.vim_files.length - 2)) : "";
            bits.push("vim: " + names.join(", ") + extra);
        }
        if (ws.dirs && ws.dirs.length > 0)
            bits.push(ws.dirs.slice(0, 2).join(" · "));
        return bits.join("  —  ");
    }

    function formatSnapStats(snap) {
        if (!snap || !snap.summary) return "";
        var s = snap.summary;
        var out = [];
        if (s.workspace_ids) out.push(s.workspace_ids.length + " ws");
        if (s.tab_count && s.tab_count > (s.kitty_count || 0)) out.push(s.tab_count + " shells");
        else if (s.kitty_count) out.push(s.kitty_count + " kitty");
        if (s.gui_count) out.push(s.gui_count + " apps");
        if (s.vim_file_count) out.push(s.vim_file_count + " vim");
        return out.join(" · ");
    }

    property string _listBuf: ""
    function refreshList() {
        sp._listBuf = "";
        listProc.running = false;
        listProc.command = ["sh", "-c", "python3 " + sp.scriptPath + " list"];
        listProc.running = true;
    }

    property string _liveBuf: ""
    function loadLiveWorkspaces() {
        sp._liveBuf = "";
        sp.liveWorkspaces = [];
        sp.liveLoading = true;
        liveProc.running = false;
        liveProc.command = ["sh", "-c", "python3 " + sp.scriptPath + " live-workspaces"];
        liveProc.running = true;
    }

    function saveProfile() {
        var wsIds = [];
        for (var i = 0; i < sp.liveWorkspaces.length; i++) {
            var wid = sp.liveWorkspaces[i].id;
            if (sp.saveWsSelection[String(wid)]) wsIds.push(String(wid));
        }
        var wsArg = (wsIds.length > 0 && wsIds.length < sp.liveWorkspaces.length) ? wsIds.join(",") : "";
        sp.statusMsg = "Saving…";
        actionProc.running = false;
        actionProc.command = [
            "sh", "-c",
            "python3 " + sp.scriptPath + " save --kind manual --notify --name \"$1\" --workspaces \"$2\"",
            "sh", sp.saveNameInput.trim(), wsArg
        ];
        actionProc.running = true;
        sp.saveMode = false;
    }

    function restoreSelected() {
        var snap = sp.selectedSnap;
        if (!snap) return;
        var chosen = chosenWorkspaceIds();
        if (chosen.length === 0) {
            sp.statusMsg = "Select at least one workspace";
            return;
        }
        var flags = "--notify";
        if (sp.skipRunning) flags += " --skip-running";
        if (sp.switchSession) {
            flags += " --switch";
            if (sp.saveFirst) flags += " --save-first";
        } else if (sp.offsetWorkspaces) {
            flags += " --offset-workspaces";
        }
        Quickshell.execDetached([
            "sh", "-c",
            "python3 " + sp.scriptPath + " restore \"$1\" --workspaces \"$2\" " + flags,
            "sh", snap.id, chosen.join(",")
        ]);
        sp.close();
    }

    function togglePinSelected() {
        var snap = sp.selectedSnap;
        if (!snap) return;
        actionProc.running = false;
        actionProc.command = ["sh", "-c", "python3 " + sp.scriptPath + " pin \"$1\" --toggle", "sh", snap.id];
        actionProc.running = true;
    }

    function commitRename() {
        var snap = sp.selectedSnap;
        var nm = sp.renameInput.trim();
        sp.renameMode = false;
        if (!snap || nm === "") return;
        actionProc.running = false;
        actionProc.command = ["sh", "-c", "python3 " + sp.scriptPath + " rename \"$1\" \"$2\"", "sh", snap.id, nm];
        actionProc.running = true;
    }

    function requestDeleteSelected() {
        var snap = sp.selectedSnap;
        if (!snap) return;
        if (sp.confirmDeleteId !== snap.id) {
            sp.confirmDeleteId = snap.id;
            confirmDelTimer.restart();
            return;
        }
        sp.confirmDeleteId = "";
        confirmDelTimer.stop();
        actionProc.running = false;
        actionProc.command = ["sh", "-c", "python3 " + sp.scriptPath + " delete \"$1\"", "sh", snap.id];
        actionProc.running = true;
    }

    function checkAutosaveState() {
        autosaveCheckProc.running = false;
        autosaveCheckProc.running = true;
    }

    function toggleAutosave() {
        var next = !sp.autosaveEnabled;
        sp.autosaveEnabled = next;
        autosaveToggleProc.running = false;
        autosaveToggleProc.command = [
            "systemctl", "--user",
            next ? "enable" : "disable",
            "--now", "session-autosave.timer"
        ];
        autosaveToggleProc.running = true;
    }

    function checkShutdownSaveState() {
        shutdownCheckProc.running = false;
        shutdownCheckProc.running = true;
    }

    function toggleShutdownSave() {
        var next = !sp.shutdownSaveEnabled;
        sp.shutdownSaveEnabled = next;
        shutdownToggleProc.running = false;
        shutdownToggleProc.command = [
            "systemctl", "--user",
            next ? "enable" : "disable",
            "--now", "session-shutdown-guard.service"
        ];
        shutdownToggleProc.running = true;
    }

    Timer {
        id: confirmDelTimer
        interval: 2600
        repeat: false
        onTriggered: sp.confirmDeleteId = ""
    }

    Process {
        id: listProc
        running: false
        stdout: SplitParser {
            splitMarker: ""
            onRead: function(chunk) { sp._listBuf += chunk; }
        }
        onExited: {
            try {
                var parsed = JSON.parse(sp._listBuf || "[]");
                sp.snapshots = Array.isArray(parsed) ? parsed : [];
            } catch (e) {
                sp.snapshots = [];
            }
            sp.statusMsg = "";
            sp.applyFilter();
        }
    }

    Process {
        id: liveProc
        running: false
        stdout: SplitParser {
            splitMarker: ""
            onRead: function(chunk) { sp._liveBuf += chunk; }
        }
        onExited: {
            try {
                var parsed = JSON.parse(sp._liveBuf || "[]");
                sp.liveWorkspaces = Array.isArray(parsed) ? parsed : [];
                sp.liveLoading = false;
            } catch (e) {
                sp.liveWorkspaces = [];
                sp.liveLoading = false;
            }
            var map = {};
            for (var i = 0; i < sp.liveWorkspaces.length; i++)
                map[String(sp.liveWorkspaces[i].id)] = true;
            sp.saveWsSelection = map;
        }
    }

    Process { id: actionProc; running: false; onExited: sp.refreshList() }
    Process { id: quickSaveProc; running: false; onExited: if (sp.open) sp.refreshList() }
    Process { id: restoreProc; running: false }

    Process {
        id: autosaveCheckProc
        running: false
        command: ["systemctl", "--user", "is-active", "--quiet", "session-autosave.timer"]
        onExited: function(code) { sp.autosaveEnabled = (code === 0); }
    }
    Process { id: autosaveToggleProc; running: false; onExited: sp.checkAutosaveState() }

    Process {
        id: shutdownCheckProc
        running: false
        command: ["systemctl", "--user", "is-enabled", "--quiet", "session-shutdown-guard.service"]
        onExited: function(code) { sp.shutdownSaveEnabled = (code === 0); }
    }
    Process { id: shutdownToggleProc; running: false; onExited: sp.checkShutdownSaveState() }

    // =====================================================================
    // SESSION OVERLAY (FocusPanel-grade rail + canvas — LazyLoaded = 0 KB idle)
    // =====================================================================
    LazyLoader {
        active: sp.open

        PanelWindow {
            id: sessionWin

            property bool _focusReleased: false
            WlrLayershell.namespace: "quickshell-session"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: sessionWin._focusReleased ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            Timer {
                interval: 60
                running: true
                onTriggered: sessionWin._focusReleased = true
            }

            anchors { top: true; bottom: true; left: true; right: true }

            Item {
                id: stage
                anchors.fill: parent
                focus: true
                opacity: 0

                Component.onCompleted: {
                    opacity = 1;
                    card.scale = 1.0;
                    stage.forceActiveFocus();
                }

                Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                Keys.onEscapePressed: {
                    if (sp.renameMode) { sp.renameMode = false; stage.forceActiveFocus(); }
                    else if (sp.saveMode) { sp.saveMode = false; stage.forceActiveFocus(); }
                    else sp.close();
                }

                Keys.onPressed: function(ev) {
                    if (sp.saveMode || sp.renameMode) return;
                    if (ev.key === Qt.Key_Down || ev.key === Qt.Key_J) {
                        if (sp.selectedIndex < sp.filteredSnapshots.length - 1) sp.selectSnapshot(sp.selectedIndex + 1);
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Up || ev.key === Qt.Key_K) {
                        if (sp.selectedIndex > 0) sp.selectSnapshot(sp.selectedIndex - 1);
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                        if (sp.selectedSnap) sp.restoreSelected();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_N) {
                        sp.openSaveDrawer();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_P) {
                        sp.togglePinSelected();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_R && sp.selectedSnap) {
                        sp.renameInput = sp.selectedSnap.name || "";
                        sp.renameMode = true;
                        renameField.forceActiveFocus();
                        renameField.selectAll();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_S) {
                        if (sp.selectedWorkspaces["scratchpad"] !== undefined) sp.toggleWs("scratchpad");
                        ev.accepted = true;
                    } else if (ev.key >= Qt.Key_1 && ev.key <= Qt.Key_9) {
                        var wid = ev.key - Qt.Key_0;
                        if (sp.selectedWorkspaces[String(wid)] !== undefined) sp.toggleWs(wid);
                        ev.accepted = true;
                    }
                }

                // Backdrop scrim
                Rectangle {
                    anchors.fill: parent
                    color: "#76040406"
                    MouseArea { anchors.fill: parent; onClicked: sp.close() }
                }

                // Main Window Card
                Rectangle {
                    id: card
                    anchors.centerIn: parent
                    width: Math.min(sessionWin.screen.width - 120, 860)
                    height: Math.min(sessionWin.screen.height - 140, 500)
                    radius: sp.cardRadius
                    color: sp.surfaceBg
                    border.width: 1
                    border.color: sp.borderColor
                    clip: true
                    scale: 0.98

                    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    MouseArea { anchors.fill: parent; z: -1 }

                    RowLayout {
                        anchors.fill: parent
                        spacing: 0

                        // =================================================
                        // LEFT RAIL (Darker surface, full height — FocusPanel style)
                        // =================================================
                        Rectangle {
                            Layout.preferredWidth: 228
                            Layout.fillHeight: true
                            color: sp.railBg

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 12
                                spacing: 8

                                // Rail Header: SESSIONS + '+' button
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 6
                                    Layout.rightMargin: 2

                                    Text {
                                        text: "SESSIONS"
                                        color: "#63636c"
                                        font.family: sp.monoFont
                                        font.pixelSize: 10
                                        font.bold: true
                                        Layout.fillWidth: true
                                    }

                                    Rectangle {
                                        id: addSnapBtn
                                        width: 24; height: 24; radius: 6
                                        color: sp.saveMode ? sp.accentColor : (addSnapMa.containsMouse ? "#1AFFFFFF" : "transparent")
                                        Behavior on color { ColorAnimation { duration: 100 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: sp.saveMode ? "×" : "+"
                                            color: sp.saveMode ? sp.fgOnAccent : "#a1a1aa"
                                            font.family: sp.monoFont
                                            font.pixelSize: 14
                                        }

                                        MouseArea {
                                            id: addSnapMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: sp.showTip(addSnapBtn, stage, sp.saveMode ? "Cancel" : "Save profile (N)")
                                            onExited: sp.hideTip()
                                            onClicked: sp.openSaveDrawer()
                                        }
                                    }
                                }

                                // Quiet filter tabs inside rail
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 2
                                    Layout.rightMargin: 2
                                    spacing: 2

                                    Repeater {
                                        model: [
                                            { id: "all",    label: "All" },
                                            { id: "pinned", label: "Pinned" },
                                            { id: "auto",   label: "Auto" }
                                        ]
                                        delegate: Rectangle {
                                            readonly property bool active: sp.filterKind === modelData.id
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 24
                                            radius: sp.innerRadius
                                            color: active ? "#14FFFFFF" : (fltMa.containsMouse ? "#0AFFFFFF" : "transparent")

                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData.label
                                                color: parent.active ? "#e4e4e7" : "#63636c"
                                                font.family: sp.uiFont
                                                font.pixelSize: 11
                                                font.weight: parent.active ? Font.Medium : Font.Normal
                                            }

                                            MouseArea {
                                                id: fltMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    sp.filterKind = modelData.id;
                                                    sp.selectedIndex = 0;
                                                    sp.applyFilter();
                                                }
                                            }
                                        }
                                    }
                                }

                                // Snapshot Rail List
                                ListView {
                                    id: snapList
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    model: sp.filteredSnapshots
                                    currentIndex: sp.selectedIndex
                                    spacing: 2
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds

                                    SlimScrollBar { target: snapList }

                                    delegate: Rectangle {
                                        id: sRow
                                        readonly property bool active: index === sp.selectedIndex
                                        readonly property var sum: modelData.summary || ({})
                                        width: snapList.width - (snapList.contentHeight > snapList.height + 1 ? 8 : 0)
                                        height: 44
                                        radius: sp.innerRadius
                                        color: active ? "#14FFFFFF" : (srMa.containsMouse ? "#0BFFFFFF" : "transparent")

                                        // 2px FocusPanel accent indicator
                                        Rectangle {
                                            visible: sRow.active
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            anchors.topMargin: 8
                                            anchors.bottomMargin: 8
                                            width: 2
                                            radius: 1
                                            color: sp.accentColor
                                        }

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 8
                                            anchors.topMargin: 6
                                            anchors.bottomMargin: 6
                                            spacing: 1

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 5

                                                Text {
                                                    visible: Boolean(modelData.pinned)
                                                    text: "󰐃"
                                                    color: sp.accentColor
                                                    font.family: sp.monoFont
                                                    font.pixelSize: 9
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.name || modelData.id
                                                    color: sRow.active ? "#f4f1ea" : "#9a9aa4"
                                                    font.family: sp.uiFont
                                                    font.pixelSize: 12
                                                    font.weight: sRow.active ? Font.Medium : Font.Normal
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    text: modelData.kind === "shutdown" ? "exit" : (modelData.kind === "autosave" ? "auto" : "")
                                                    color: "#52525b"
                                                    font.family: sp.monoFont
                                                    font.pixelSize: 9
                                                }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: (sum.workspace_ids ? sum.workspace_ids.length : 0) + " ws · "
                                                      + ((sum.tab_count && sum.tab_count > (sum.kitty_count || 0)) ? (sum.tab_count + " shells") : ((sum.kitty_count || 0) + " kitty"))
                                                      + (sum.vim_file_count ? (" · " + sum.vim_file_count + " vim") : "")
                                                color: "#5a5a64"
                                                font.family: sp.monoFont
                                                font.pixelSize: 9
                                                elide: Text.ElideRight
                                            }
                                        }

                                        MouseArea {
                                            id: srMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: function(ev) {
                                                sp.selectSnapshot(index);
                                                if (ev.button === Qt.RightButton) {
                                                    sp.renameInput = modelData.name || "";
                                                    sp.renameMode = true;
                                                    renameField.forceActiveFocus();
                                                    renameField.selectAll();
                                                }
                                            }
                                            onDoubleClicked: {
                                                sp.selectSnapshot(index);
                                                sp.restoreSelected();
                                            }
                                        }
                                    }
                                }

                                // Rail Footer: Background Automation Toggles (cleanly separated from Restore!)
                                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: "#10FFFFFF" }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 6
                                    Layout.rightMargin: 4
                                    Layout.topMargin: 2
                                    spacing: 6

                                    // Toggle 1: 5m Autosave
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            Layout.fillWidth: true
                                            text: "Autosave (5m)"
                                            color: sp.autosaveEnabled ? "#c4c4cc" : "#5a5a64"
                                            font.family: sp.uiFont
                                            font.pixelSize: 11
                                        }
                                        Rectangle {
                                            width: 28; height: 15; radius: 8
                                            color: sp.autosaveEnabled ? sp.accentColor : "#1EFFFFFF"
                                            Behavior on color { ColorAnimation { duration: 120 } }
                                            Rectangle {
                                                width: 11; height: 11; radius: 6
                                                y: 2
                                                x: sp.autosaveEnabled ? 15 : 2
                                                color: sp.autosaveEnabled ? sp.fgOnAccent : "#71717a"
                                                Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                anchors.margins: -4
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: sp.toggleAutosave()
                                            }
                                        }
                                    }

                                    // Toggle 2: Pre-shutdown / logout save
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            Layout.fillWidth: true
                                            text: "Save on exit"
                                            color: sp.shutdownSaveEnabled ? "#c4c4cc" : "#5a5a64"
                                            font.family: sp.uiFont
                                            font.pixelSize: 11
                                        }
                                        Rectangle {
                                            width: 28; height: 15; radius: 8
                                            color: sp.shutdownSaveEnabled ? sp.accentColor : "#1EFFFFFF"
                                            Behavior on color { ColorAnimation { duration: 120 } }
                                            Rectangle {
                                                width: 11; height: 11; radius: 6
                                                y: 2
                                                x: sp.shutdownSaveEnabled ? 15 : 2
                                                color: sp.shutdownSaveEnabled ? sp.fgOnAccent : "#71717a"
                                                Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                anchors.margins: -4
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: sp.toggleShutdownSave()
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Subtle hairline separating rail and canvas
                        Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: "#10FFFFFF" }

                        // =================================================
                        // RIGHT MAIN CANVAS
                        // =================================================
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 0

                                // ── SAVE PROFILE VIEW (replaces header cleanly when saveMode is active) ──
                                Rectangle {
                                    visible: sp.saveMode
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: saveBoxCol.implicitHeight + 24
                                    color: "#0AFFFFFF"

                                    ColumnLayout {
                                        id: saveBoxCol
                                        anchors.fill: parent
                                        anchors.leftMargin: 20
                                        anchors.rightMargin: 20
                                        anchors.topMargin: 12
                                        anchors.bottomMargin: 12
                                        spacing: 10

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Rectangle {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 34
                                                radius: sp.innerRadius
                                                color: "#12FFFFFF"

                                                TextInput {
                                                    id: profileInput
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 12
                                                    anchors.rightMargin: 12
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    color: "#f4f1ea"
                                                    selectionColor: sp.accentColor
                                                    selectedTextColor: sp.fgOnAccent
                                                    font.family: sp.uiFont
                                                    font.pixelSize: 13
                                                    text: sp.saveNameInput
                                                    onTextChanged: sp.saveNameInput = text
                                                    Keys.onReturnPressed: sp.saveProfile()
                                                    Keys.onEscapePressed: { sp.saveMode = false; stage.forceActiveFocus(); }

                                                    Component.onCompleted: if (sp.saveMode) forceActiveFocus()
                                                    Connections {
                                                        target: sp
                                                        function onSaveModeChanged() {
                                                            if (sp.saveMode) profileInput.forceActiveFocus();
                                                        }
                                                    }

                                                    Text {
                                                        visible: profileInput.text === ""
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: "Name this profile (e.g. kernel, autosar, web)…"
                                                        color: "#5a5a64"
                                                        font.family: sp.uiFont
                                                        font.pixelSize: 12
                                                    }
                                                }
                                            }

                                            Rectangle {
                                                Layout.preferredWidth: 74
                                                Layout.preferredHeight: 34
                                                radius: sp.innerRadius
                                                color: sp.accentColor

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "Save"
                                                    color: sp.fgOnAccent
                                                    font.family: sp.uiFont
                                                    font.pixelSize: 12
                                                    font.bold: true
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: sp.saveProfile()
                                                }
                                            }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Text {
                                                text: "Workspaces"
                                                color: "#63636c"
                                                font.family: sp.monoFont
                                                font.pixelSize: 10
                                            }

                                            Flow {
                                                Layout.fillWidth: true
                                                spacing: 6

                                                Repeater {
                                                    model: sp.liveWorkspaces
                                                    delegate: Rectangle {
                                                        readonly property bool on: Boolean(sp.saveWsSelection[String(modelData.id)])
                                                        width: swLbl.implicitWidth + 16
                                                        height: 24
                                                        radius: 6
                                                        color: on ? sp.accentColor : "#10FFFFFF"
                                                        Behavior on color { ColorAnimation { duration: 100 } }

                                                        Text {
                                                            id: swLbl
                                                            anchors.centerIn: parent
                                                            text: (String(modelData.id) === "scratchpad" ? "SP" : ("WS " + modelData.id)) + " (" + modelData.window_count + ")"
                                                            color: parent.on ? sp.fgOnAccent : "#8a8a93"
                                                            font.family: sp.monoFont
                                                            font.pixelSize: 10
                                                            font.bold: parent.on
                                                        }

                                                        MouseArea {
                                                            anchors.fill: parent
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: sp.toggleSaveWs(modelData.id)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle { visible: sp.saveMode; Layout.fillWidth: true; Layout.preferredHeight: 1; color: "#10FFFFFF" }

                                // ── INSPECTOR BODY ──
                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    ColumnLayout {
                                        visible: sp.saveMode || sp.selectedSnap !== null
                                        anchors.fill: parent
                                        anchors.leftMargin: 20
                                        anchors.rightMargin: 20
                                        anchors.topMargin: 16
                                        anchors.bottomMargin: 12
                                        spacing: 12

                                        // Save-mode header: we're previewing the LIVE session, not a snapshot
                                        ColumnLayout {
                                            visible: sp.saveMode
                                            Layout.fillWidth: true
                                            spacing: 2
                                            Text {
                                                text: "Current session"
                                                color: "#e4e4e7"
                                                font.family: sp.uiFont; font.pixelSize: 17; font.bold: true
                                            }
                                            Text {
                                                text: sp.liveLoading ? "Scanning open windows…"
                                                      : "This is what will be saved · uncheck workspaces to leave them out"
                                                color: "#63636c"
                                                font.family: sp.monoFont; font.pixelSize: 10
                                            }
                                        }

                                        // Header: Title + Stats + Tooltipped Actions + Close
                                        RowLayout {
                                            visible: !sp.saveMode
                                            Layout.fillWidth: true
                                            spacing: 6

                                            ColumnLayout {
                                                visible: !sp.renameMode
                                                Layout.fillWidth: true
                                                spacing: 2

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: sp.selectedSnap ? sp.selectedSnap.name : ""
                                                    color: "#f4f1ea"
                                                    font.family: sp.uiFont
                                                    font.pixelSize: 17
                                                    font.bold: true
                                                    elide: Text.ElideRight
                                                }

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 6

                                                    Text {
                                                        text: sp.selectedSnap ? ((sp.selectedSnap.display_time || "") + "  ·  " + sp.formatSnapStats(sp.selectedSnap)) : ""
                                                        color: "#71717a"
                                                        font.family: sp.monoFont
                                                        font.pixelSize: 10
                                                    }

                                                    Text {
                                                        visible: Boolean(sp.selectedSnap && sp.selectedSnap.partial_fallback)
                                                        Layout.fillWidth: true
                                                        text: "· pre-IPC"
                                                        color: "#a18a5c"
                                                        font.family: sp.monoFont
                                                        font.pixelSize: 10
                                                        elide: Text.ElideRight

                                                        MouseArea {
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            onEntered: sp.showTip(parent, stage, "Captured before Kitty restart (dirs & cmds saved; scrollback starts after next Kitty launch)")
                                                            onExited: sp.hideTip()
                                                        }
                                                    }
                                                }
                                            }

                                            // Inline rename field
                                            Rectangle {
                                                visible: sp.renameMode
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 32
                                                radius: sp.innerRadius
                                                color: "#14FFFFFF"

                                                TextInput {
                                                    id: renameField
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 10
                                                    anchors.rightMargin: 10
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    color: "#f4f1ea"
                                                    selectionColor: sp.accentColor
                                                    selectedTextColor: sp.fgOnAccent
                                                    font.family: sp.uiFont
                                                    font.pixelSize: 13
                                                    text: sp.renameInput
                                                    onTextChanged: sp.renameInput = text
                                                    Keys.onReturnPressed: { sp.commitRename(); stage.forceActiveFocus(); }
                                                    Keys.onEscapePressed: { sp.renameMode = false; stage.forceActiveFocus(); }
                                                }
                                            }

                                            // Rename
                                            Rectangle {
                                                id: renBtn
                                                Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: 7
                                                color: renMa.containsMouse ? "#16FFFFFF" : "transparent"
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: sp.renameMode ? "✓" : "󰏫"
                                                    color: sp.renameMode ? sp.accentColor : (renMa.containsMouse ? "#f4f1ea" : "#71717a")
                                                    font.family: sp.monoFont; font.pixelSize: 13
                                                }
                                                MouseArea {
                                                    id: renMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onEntered: sp.showTip(renBtn, stage, sp.renameMode ? "Save name" : "Rename (R)")
                                                    onExited: sp.hideTip()
                                                    onClicked: {
                                                        sp.hideTip();
                                                        if (sp.renameMode) { sp.commitRename(); stage.forceActiveFocus(); }
                                                        else if (sp.selectedSnap) {
                                                            sp.renameInput = sp.selectedSnap.name || "";
                                                            sp.renameMode = true;
                                                            renameField.forceActiveFocus();
                                                            renameField.selectAll();
                                                        }
                                                    }
                                                }
                                            }

                                            // Pin
                                            Rectangle {
                                                id: pinBtn
                                                readonly property bool isPinned: Boolean(sp.selectedSnap && sp.selectedSnap.pinned)
                                                Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: 7
                                                color: isPinned ? "#18FFFFFF" : (pinMa.containsMouse ? "#16FFFFFF" : "transparent")
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "󰐃"
                                                    color: parent.isPinned ? sp.accentColor : (pinMa.containsMouse ? "#f4f1ea" : "#71717a")
                                                    font.family: sp.monoFont; font.pixelSize: 13
                                                }
                                                MouseArea {
                                                    id: pinMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onEntered: sp.showTip(pinBtn, stage, pinBtn.isPinned ? "Unpin (P)" : "Pin profile (P)")
                                                    onExited: sp.hideTip()
                                                    onClicked: { sp.hideTip(); sp.togglePinSelected(); }
                                                }
                                            }

                                            // Delete (2-click armed confirm)
                                            Rectangle {
                                                id: delBtn
                                                readonly property bool armed: Boolean(sp.selectedSnap && sp.confirmDeleteId === sp.selectedSnap.id)
                                                Layout.preferredWidth: armed ? 64 : 28
                                                Layout.preferredHeight: 28; radius: 7
                                                color: armed ? "#38dc2626" : (delMa.containsMouse ? "#24dc2626" : "transparent")
                                                Behavior on Layout.preferredWidth { NumberAnimation { duration: 110 } }
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: parent.armed ? "Sure?" : "󰆴"
                                                    color: parent.armed ? "#fca5a5" : (delMa.containsMouse ? "#f87171" : "#71717a")
                                                    font.family: parent.armed ? sp.uiFont : sp.monoFont
                                                    font.pixelSize: parent.armed ? 11 : 13
                                                    font.bold: parent.armed
                                                }
                                                MouseArea {
                                                    id: delMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onEntered: sp.showTip(delBtn, stage, delBtn.armed ? "Click again to delete" : "Delete snapshot")
                                                    onExited: sp.hideTip()
                                                    onClicked: { sp.hideTip(); sp.requestDeleteSelected(); }
                                                }
                                            }

                                            // Close
                                            Rectangle {
                                                id: closeBtn
                                                Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: 7
                                                color: closeMa.containsMouse ? "#16FFFFFF" : "transparent"
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "✕"
                                                    color: closeMa.containsMouse ? "#f4f1ea" : "#63636c"
                                                    font.family: sp.uiFont; font.pixelSize: 12
                                                }
                                                MouseArea {
                                                    id: closeMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: sp.close()
                                                }
                                            }
                                        }

                                        // Subheader: WORKSPACES + All / None
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                text: "WORKSPACES"
                                                color: "#63636c"
                                                font.family: sp.monoFont
                                                font.pixelSize: 10
                                                font.bold: true
                                            }
                                            Text {
                                                text: "· click row to inspect, check to include"
                                                color: "#4a4a54"
                                                font.family: sp.monoFont
                                                font.pixelSize: 10
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                text: "All"
                                                color: allMa.containsMouse ? "#f4f1ea" : "#71717a"
                                                font.family: sp.uiFont; font.pixelSize: 11
                                                MouseArea { id: allMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sp.setAllWs(true) }
                                            }
                                            Text { text: "/"; color: "#3f3f46"; font.pixelSize: 11 }
                                            Text {
                                                text: "None"
                                                color: noneMa.containsMouse ? "#f4f1ea" : "#71717a"
                                                font.family: sp.uiFont; font.pixelSize: 11
                                                MouseArea { id: noneMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sp.setAllWs(false) }
                                            }
                                        }

                                        // Expandable Workspace Cards with Real App Icons
                                        ListView {
                                            id: wsList
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            spacing: 5
                                            clip: true
                                            boundsBehavior: Flickable.StopAtBounds
                                            model: sp.saveMode ? sp.liveWorkspaces
                                                   : ((sp.selectedSnap && sp.selectedSnap.summary && sp.selectedSnap.summary.workspaces) ? sp.selectedSnap.summary.workspaces : [])

                                            SlimScrollBar { target: wsList }

                                            delegate: Rectangle {
                                                id: wsCard
                                                readonly property bool checked: sp.isWsChecked(modelData.id)
                                                readonly property bool expanded: Boolean(sp.expandedWorkspaces[String(modelData.id)])
                                                readonly property var entries: modelData.entries || []
                                                readonly property bool canExpand: entries.length > 0
                                                readonly property string subTxt: sp.formatWsSubline(modelData)

                                                width: wsList.width - (wsList.contentHeight > wsList.height + 1 ? 8 : 0)
                                                height: wsCardCol.implicitHeight + 18
                                                radius: sp.innerRadius
                                                color: checked ? (wsMa.containsMouse ? "#14FFFFFF" : "#0CFFFFFF") : (wsMa.containsMouse ? "#08FFFFFF" : "#04FFFFFF")
                                                Behavior on color { ColorAnimation { duration: 100 } }

                                                ColumnLayout {
                                                    id: wsCardCol
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.top: parent.top
                                                    anchors.leftMargin: 12
                                                    anchors.rightMargin: 12
                                                    anchors.topMargin: 9
                                                    spacing: 8

                                                    RowLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 10

                                                        // Checkbox (dedicated hit target)
                                                        Item {
                                                            Layout.preferredWidth: 22
                                                            Layout.preferredHeight: 22
                                                            Rectangle {
                                                                anchors.centerIn: parent
                                                                width: 15; height: 15; radius: 4
                                                                color: wsCard.checked ? sp.accentColor : "#18FFFFFF"
                                                                Behavior on color { ColorAnimation { duration: 100 } }
                                                                Text {
                                                                    visible: wsCard.checked
                                                                    anchors.centerIn: parent
                                                                    text: "✓"
                                                                    color: sp.fgOnAccent
                                                                    font.pixelSize: 9; font.bold: true
                                                                }
                                                            }
                                                            MouseArea {
                                                                anchors.fill: parent
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: sp.toggleAnyWs(modelData.id)
                                                            }
                                                        }

                                                        // Workspace number pill
                                                        Text {
                                                            text: String(modelData.id) === "scratchpad" ? "SP" : String(modelData.id).padStart(2, "0")
                                                            color: wsCard.checked ? sp.accentColor : "#52525b"
                                                            font.family: sp.monoFont
                                                            font.pixelSize: 12
                                                            font.bold: true
                                                            Layout.preferredWidth: 22
                                                        }

                                                        // Real Desktop App Icons
                                                        RowLayout {
                                                            spacing: 4
                                                            Repeater {
                                                                model: sp.wsIconClasses(modelData)
                                                                delegate: Item {
                                                                    readonly property string iconSrc: sp.appIconUrl(modelData)
                                                                    Layout.preferredWidth: 18
                                                                    Layout.preferredHeight: 18
                                                                    Image {
                                                                        visible: iconSrc !== ""
                                                                        anchors.fill: parent
                                                                        source: iconSrc
                                                                        sourceSize.width: 24
                                                                        sourceSize.height: 24
                                                                        smooth: true
                                                                        opacity: wsCard.checked ? 0.95 : 0.4
                                                                    }
                                                                    Rectangle {
                                                                        visible: iconSrc === ""
                                                                        anchors.fill: parent
                                                                        radius: 4
                                                                        color: "#1AFFFFFF"
                                                                        Text {
                                                                            anchors.centerIn: parent
                                                                            text: String(modelData).charAt(0).toUpperCase()
                                                                            color: "#a1a1aa"
                                                                            font.family: sp.monoFont
                                                                            font.pixelSize: 9
                                                                            font.bold: true
                                                                        }
                                                                    }
                                                                }
                                                            }
                                                        }

                                                        // Summary text
                                                        ColumnLayout {
                                                            Layout.fillWidth: true
                                                            spacing: 1
                                                            Text {
                                                                Layout.fillWidth: true
                                                                text: sp.formatWsHeadline(modelData)
                                                                color: wsCard.checked ? "#f4f1ea" : "#63636c"
                                                                font.family: sp.uiFont
                                                                font.pixelSize: 12
                                                                font.weight: Font.Medium
                                                                elide: Text.ElideRight
                                                            }
                                                            Text {
                                                                visible: !wsCard.expanded && wsCard.subTxt !== ""
                                                                Layout.fillWidth: true
                                                                text: wsCard.subTxt
                                                                color: "#6e6e78"
                                                                font.family: sp.monoFont
                                                                font.pixelSize: 10
                                                                elide: Text.ElideRight
                                                            }
                                                        }

                                                        // Expand chevron
                                                        Text {
                                                            visible: wsCard.canExpand
                                                            text: wsCard.expanded ? "▾" : "▸"
                                                            color: "#63636c"
                                                            font.family: sp.monoFont
                                                            font.pixelSize: 12
                                                        }
                                                    }

                                                    // Expanded Per-Tab / Vim / Directory Breakdown
                                                    ColumnLayout {
                                                        visible: wsCard.expanded && wsCard.entries.length > 0
                                                        Layout.fillWidth: true
                                                        Layout.leftMargin: 32
                                                        Layout.bottomMargin: 4
                                                        spacing: 4

                                                        Repeater {
                                                            model: wsCard.entries
                                                            delegate: RowLayout {
                                                                Layout.fillWidth: true
                                                                spacing: 8

                                                                Rectangle {
                                                                    Layout.preferredWidth: tagLbl.implicitWidth + 10
                                                                    Layout.preferredHeight: 16
                                                                    radius: 4
                                                                    color: modelData.kind === "vim" ? "#2622c55e"
                                                                           : (modelData.kind === "cmd" ? "#24f59e0b"
                                                                           : (modelData.kind === "gui" ? "#248b5cf6" : "#14FFFFFF"))

                                                                    Text {
                                                                        id: tagLbl
                                                                        anchors.centerIn: parent
                                                                        text: modelData.kind === "vim" ? "VIM"
                                                                              : (modelData.kind === "cmd" ? "CMD"
                                                                              : (modelData.kind === "gui" ? "APP" : "SH"))
                                                                        color: modelData.kind === "vim" ? "#86efac"
                                                                               : (modelData.kind === "cmd" ? "#fcd34d"
                                                                               : (modelData.kind === "gui" ? "#c4b5fd" : "#8a8a93"))
                                                                        font.family: sp.monoFont
                                                                        font.pixelSize: 8
                                                                        font.bold: true
                                                                    }
                                                                }

                                                                Text {
                                                                    Layout.fillWidth: true
                                                                    text: modelData.label + (modelData.count > 1 ? ("  ×" + modelData.count) : "")
                                                                    color: "#d4d4d8"
                                                                    font.family: sp.monoFont
                                                                    font.pixelSize: 10
                                                                    elide: Text.ElideRight
                                                                }

                                                                Text {
                                                                    visible: modelData.kind !== "shell" && modelData.sub !== ""
                                                                    text: modelData.sub
                                                                    color: "#5a5a64"
                                                                    font.family: sp.monoFont
                                                                    font.pixelSize: 9
                                                                    elide: Text.ElideRight
                                                                    Layout.maximumWidth: 160
                                                                }
                                                            }
                                                        }
                                                    }
                                                }

                                                MouseArea {
                                                    id: wsMa
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 34
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        if (wsCard.canExpand) sp.toggleExpandWs(modelData.id);
                                                        else sp.toggleAnyWs(modelData.id);
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Empty state
                                    Column {
                                        visible: !sp.saveMode && sp.selectedSnap === null
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: "No saved sessions"
                                            color: "#8a8a93"
                                            font.family: sp.uiFont; font.pixelSize: 13; font.weight: Font.Medium
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: "Press N or click + to capture a profile"
                                            color: "#52525b"
                                            font.family: sp.monoFont; font.pixelSize: 11
                                        }
                                    }
                                }

                                // ── CLEAN RESTORE FOOTER (Restore controls only!) ──
                                Rectangle { visible: !sp.saveMode; Layout.fillWidth: true; Layout.preferredHeight: 1; color: "#10FFFFFF" }

                                Item {
                                    visible: !sp.saveMode
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 50

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 20
                                        anchors.rightMargin: 20
                                        spacing: 14

                                        // Restore option 1: Skip running apps
                                        Item {
                                            Layout.preferredWidth: skipR.implicitWidth + 4
                                            Layout.preferredHeight: 26
                                            RowLayout {
                                                id: skipR
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Rectangle {
                                                    width: 7; height: 7; radius: 4
                                                    color: sp.skipRunning ? sp.accentColor : "#3f3f46"
                                                }
                                                Text {
                                                    text: "Skip open apps"
                                                    color: sp.skipRunning ? "#c4c4cc" : "#5a5a64"
                                                    font.family: sp.uiFont; font.pixelSize: 11
                                                }
                                            }
                                            MouseArea {
                                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onEntered: sp.showTip(parent, stage, "Don't duplicate Discord, Zen, etc. if already running")
                                                onExited: sp.hideTip()
                                                onClicked: sp.skipRunning = !sp.skipRunning
                                            }
                                        }

                                        // Restore option 2: Shift to empty workspaces
                                        Item {
                                            Layout.preferredWidth: empR.implicitWidth + 4
                                            Layout.preferredHeight: 26
                                            RowLayout {
                                                id: empR
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Rectangle {
                                                    width: 7; height: 7; radius: 4
                                                    color: sp.offsetWorkspaces ? sp.accentColor : "#3f3f46"
                                                }
                                                Text {
                                                    text: "Open on empty WS"
                                                    color: sp.offsetWorkspaces ? "#c4c4cc" : "#5a5a64"
                                                    font.family: sp.uiFont; font.pixelSize: 11
                                                }
                                            }
                                            MouseArea {
                                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onEntered: sp.showTip(parent, stage, "Place restored windows on unused workspaces instead of original IDs")
                                                onExited: sp.hideTip()
                                                onClicked: {
                                                    sp.offsetWorkspaces = !sp.offsetWorkspaces;
                                                    if (sp.offsetWorkspaces) sp.switchSession = false;
                                                }
                                            }
                                        }

                                        // Restore option 3: Project switch (close current session first)
                                        Item {
                                            Layout.preferredWidth: swR.implicitWidth + 4
                                            Layout.preferredHeight: 26
                                            RowLayout {
                                                id: swR
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Rectangle {
                                                    width: 7; height: 7; radius: 4
                                                    color: sp.switchSession ? sp.accentColor : "#3f3f46"
                                                }
                                                Text {
                                                    text: "Close current"
                                                    color: sp.switchSession ? "#c4c4cc" : "#5a5a64"
                                                    font.family: sp.uiFont; font.pixelSize: 11
                                                }
                                            }
                                            MouseArea {
                                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onEntered: sp.showTip(parent, stage, "Switch project: close current windows first (apps the snapshot also uses are kept & moved)")
                                                onExited: sp.hideTip()
                                                onClicked: {
                                                    sp.switchSession = !sp.switchSession;
                                                    if (sp.switchSession) sp.offsetWorkspaces = false;
                                                }
                                            }
                                        }

                                        // Restore option 3b: Save current session before switching
                                        Item {
                                            visible: sp.switchSession
                                            Layout.preferredWidth: svR.implicitWidth + 4
                                            Layout.preferredHeight: 26
                                            RowLayout {
                                                id: svR
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Rectangle {
                                                    width: 7; height: 7; radius: 4
                                                    color: sp.saveFirst ? sp.accentColor : "#3f3f46"
                                                }
                                                Text {
                                                    text: "Save first"
                                                    color: sp.saveFirst ? "#c4c4cc" : "#5a5a64"
                                                    font.family: sp.uiFont; font.pixelSize: 11
                                                }
                                            }
                                            MouseArea {
                                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onEntered: sp.showTip(parent, stage, sp.saveFirst ? "Current session is snapshotted before closing" : "Current windows are closed WITHOUT saving")
                                                onExited: sp.hideTip()
                                                onClicked: sp.saveFirst = !sp.saveFirst
                                            }
                                        }

                                        Text {
                                            visible: sp.statusMsg !== ""
                                            text: sp.statusMsg
                                            color: sp.accentColor
                                            font.family: sp.monoFont; font.pixelSize: 10
                                        }

                                        Item { Layout.fillWidth: true }

                                        // Primary CTA
                                        Rectangle {
                                            readonly property int count: sp.chosenWorkspaceIds().length
                                            visible: sp.selectedSnap !== null
                                            Layout.preferredWidth: ctaRow.implicitWidth + 24
                                            Layout.preferredHeight: 32
                                            radius: sp.innerRadius
                                            color: count > 0 ? sp.accentColor : "#16FFFFFF"
                                            opacity: count > 0 ? (ctaMa.containsMouse ? 0.9 : 1.0) : 0.4

                                            RowLayout {
                                                id: ctaRow
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Text {
                                                    text: (sp.switchSession ? "Switch · " : "Restore · ") + parent.parent.count + " ws"
                                                    color: parent.parent.count > 0 ? sp.fgOnAccent : "#71717a"
                                                    font.family: sp.uiFont; font.pixelSize: 12; font.bold: true
                                                }
                                                Text {
                                                    text: "↵"
                                                    color: parent.parent.count > 0 ? sp.fgOnAccent : "#71717a"
                                                    opacity: 0.7
                                                    font.family: sp.monoFont; font.pixelSize: 11
                                                }
                                            }

                                            MouseArea {
                                                id: ctaMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: sp.restoreSelected()
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Floating Tooltip (matches FocusPanel.qml)
                Rectangle {
                    visible: sp.tipText !== ""
                    width: tipLbl.implicitWidth + 14
                    height: 22
                    x: Math.max(8, Math.min(sp.tipAnchorX - width / 2, stage.width - width - 8))
                    y: Math.max(8, Math.min(sp.tipAnchorY, stage.height - height - 8))
                    radius: 5
                    color: "#FF16161D"
                    border.width: 1
                    border.color: "#24FFFFFF"
                    z: 95

                    Text {
                        id: tipLbl
                        anchors.centerIn: parent
                        text: sp.tipText
                        color: "#e4e4e7"
                        font.family: sp.uiFont
                        font.pixelSize: 11
                    }
                }
            }
        }
    }
}
