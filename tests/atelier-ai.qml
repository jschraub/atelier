import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import "." as Atelier
import "LayoutChecks.js" as Layout
import "Focus.js" as Focus

ShellRoot {
    QtObject {
        id: fake
        property var aiService: service
        property string panel: "ai"
        function close() { fake.panel = ""; }
    }
    QtObject {
        id: service
        property string mode: "ask"
        property string draft: ""
        readonly property bool newAskDraft: !!draft && !chat.id
        readonly property var askModel: selectedModel
        function chooseModel(model) { selectedModel = model; }
        function editAsk(text) { draft = text; }
        property var workDraft: ({ text: "", sessionId: "" })
        property string filter: ""
        property var selectedModel: null
        property var defaultModel: ({ id: "fixture", providerID: "local" })
        property var selectedSession: null
        property var models: [{ id: "fixture", providerID: "local", name: "Fixture", label: "Local / Fixture" }]
        property var providers: [{ id: "local", name: "Local", activation: "enabled" }]
        property var projects: [{ id: "project", name: "Fixture project", directory: "/home/test/project" }]
        property var sessions: [
            { id: "sesOne", title: "Fixture work", directory: "/home/test/project", status: "Working", model: { id: "fixture", providerID: "local" } },
            { id: "sesTwo", title: "Other work", directory: "/home/test/other", status: "Idle" }
        ]
        property var asks: []
        property var chat: ({ messages: [] })
        property bool askBusy: false
        property bool workBusy: false
        property bool connected: true
        property bool started: true
        property bool refreshing: false
        property bool stale: false
        property string liveState: "live"
        property string lastSynced: "2026-11-29T12:00:00Z"
        property var connectionIssue: null
        property var actionIssue: null
        property string messageKind: "info"
        property int loadRequest: 0
        property int cancelRequest: 0
        property bool canAsk: connected && initialized
        property bool canWork: connected && initialized
        property string statusLabel: connected ? "OpenCode connected" : "OpenCode unavailable"
        property string askBlocker: ""
        property var pendingLaunch: null
        signal workFinished(string action, bool ok)
        property bool initialized: true
        property bool allowWeb: true
        property bool settingsAllowWeb: true
        property int retentionDays: 0
        property int settingsRetentionDays: 0
        property var history: ({ items: [], more: false, limited: false, filter: "active", checkedAt: "" })
        property var historyPlan: null
        property bool historyBusy: false
        property string restoreChatID: ""
        property bool pendingSubmit: false
        property bool moreSessions: false
        property bool attentionComplete: true
        property string message: ""
        property string targetLabel: "OpenCode default"
        property var requests: []
        function send(action, extra) {
            requests = requests.concat([Object.assign({ action: action }, extra || {})]);
            if (action === "preferences") allowWeb = extra.allowWeb;
        }
        function refresh() { send("refresh"); }
        function startService() { send("start"); }
        function openHistory() { send("history-list", { reset: true }); }
        function cancelHistoryPlan() { historyPlan = null; }
        function historyAction(action, extra) { send(action, extra); }
        function newQuestion() { send("new"); chat = { messages: [] }; }
        function interruptAsk() { send("cancel"); }
        function submitAsk() { if (!askBusy && draft.trim()) send("ask", { prompt: draft }); }
        function work(action, extra) { if (!workBusy) send(action, extra); }
    }
    FloatingWindow {
        id: window
        implicitWidth: 820; implicitHeight: 760
        color: Atelier.Theme.panel
        Atelier.AIPanel {
            id: panel
            anchors { left: parent.left; top: parent.top; margins: 20 }
            height: matrix.enabledTest ? implicitHeight : 720
            width: 780
            shell: fake
            Component.onCompleted: focusInitial()
        }
        TestCase { id: keyboard; when: false }
        Shortcut { sequence: "Escape"; onActivated: if (!panel.dismiss()) fake.close(); autoRepeat: false }
    }
    Timer {
        id: matrix
        readonly property bool enabledTest: Quickshell.env("ATELIER_LAYOUT_TEST") === "1"
        readonly property var widths: [408, 568, 780, 408]
        readonly property var scenarios: ["thinking", "interrupting", "work", "history", "review", "settings", "recovery"]
        property int step: -1
        interval: 80; running: enabledTest; repeat: true
        onTriggered: {
            if (step >= 0) {
                const errors = Layout.overflow(panel);
                if (errors.length) console.error("OVERFLOW", scenarios[step % scenarios.length], panel.width, JSON.stringify(errors));
                if (service.askBusy) {
                    const interrupt = find(panel, "ai-interrupt");
                    const open = find(panel, "ai-open-chat");
                    const stacked = open.mapToItem(panel, 0, 0).y >= interrupt.mapToItem(panel, 0, interrupt.height).y;
                    if (!interrupt.visible || !open.visible || stacked !== (panel.width === 408))
                        console.error("Unexpected Ask action layout", panel.width, open.parent.width, open.parent.columns,
                                      interrupt.parent.implicitWidth, open.implicitWidth, open.y, interrupt.parent.y, interrupt.height);
                    if (!service.cancelRequest) {
                        interrupt.forceActiveFocus(Qt.TabFocusReason);
                        Focus.cycle(panel, interrupt, true);
                        if (!open.activeFocus) console.error("Tab missed open chat");
                        Focus.cycle(panel, open, false);
                        if (!interrupt.activeFocus) console.error("Backtab missed interrupt");
                    }
                }
            }
            if (++step === scenarios.length * widths.length) {
                console.log("DESKTOP_LAYOUT_OK");
                Qt.quit();
                return;
            }
            const scene = scenarios[step % scenarios.length];
            const longId = "fixture".repeat(16);
            panel.width = widths[Math.floor(step / scenarios.length)];
            service.mode = ["thinking", "interrupting", "recovery"].includes(scene) ? "ask" : scene === "review" ? "history" : scene;
            service.chat = { id: "fixture", messages: [{ role: "user", text: longId }] };
            service.targetLabel = "OpenCode / " + longId;
            service.askBusy = ["thinking", "interrupting"].includes(scene);
            service.cancelRequest = scene === "interrupting" ? 1 : 0;
            service.workBusy = scene === "work";
            service.retentionDays = 30;
            service.history = { items: [{ id: "fixture", title: longId, managed: true }], more: true, filter: "active" };
            service.historyPlan = scene === "review" ? { items: service.history.items, token: "fixture" } : null;
            service.connected = service.started = scene !== "recovery";
            service.stale = !service.connected;
            service.connectionIssue = service.connected ? null : { recovery: "connect", message: "Reconnect to " + longId };
        }
    }
    IpcHandler {
        target: "test"
        function key(sequence: string): void {
            window.contentItem.Window.window.requestActivate();
            keyboard.keySequence(sequence);
        }
        function draft(value: string): void { service.draft = value; }
        function followup(value: string): void { panel.editWork(value); }
        function filter(value: string): void { panel.workSearch = value; }
        function resize(contentWidth: int): void { panel.width = contentWidth; }
        function busy(): void { service.askBusy = true; service.workBusy = true; }
        function newWork(): void { panel.creating = true; }
        function workDirectory(): void { find(panel, "ai-work-directory").text = "/home/test/project"; }
        function catalog(restore: bool): void {
            const other = { id: "fixture", providerID: "other", label: "Other / Fixture" };
            service.models = restore ? [other, service.selectedModel] : [other];
        }
        function workResult(action: string, ok: bool): void { service.workFinished(action, ok); }
        function settings(): void { service.mode = "settings"; }
        function focusControl(name: string): void {
            const found = find(panel, name);
            if (found) found.forceActiveFocus(Qt.TabFocusReason);
        }
        function mouseFocus(name: string): void {
            const found = find(panel, name);
            if (found) keyboard.mouseClick(found, found.width / 2, found.height / 2);
        }
        function status(): string {
            const connection = find(panel, "ai-connection-status");
            return JSON.stringify({ mode: service.mode, draft: service.draft, requests: service.requests,
                width: panel.width, statusFits: !connection.truncated && connection.width > 0
                    && connection.mapToItem(panel, connection.width, 0).x <= panel.width + 1,
                panelHeight: panel.panelHeight, pinned: !!panel.pinned,
                canSendWork: panel.canSendWork, workDraft: service.workDraft,
                selected: service.selectedSession ? service.selectedSession.id : "", creating: panel.creating,
                createEnabled: find(panel, "ai-work-create").enabled,
                workModelIndex: find(panel, "ai-work-model").currentIndex,
                panel: fake.panel, focused: window.contentItem.Window.activeFocusItem
                    ? window.contentItem.Window.activeFocusItem.objectName : "",
                allowWeb: service.allowWeb, settingsAllowWeb: service.settingsAllowWeb,
                popup: find(panel, "ai-model").popup.visible,
                popupColor: String(find(panel, "ai-model").popup.background.color),
                fieldColor: String(find(panel, "ai-model").background.color),
                expectedPanel: String(Atelier.Theme.panel), expectedField: String(Atelier.Theme.background),
                promptOutline: find(panel, "ai-prompt").background.border.width,
                promptVisual: find(panel, "ai-prompt").keyboardFocus,
                promptFocus: find(panel, "ai-prompt").activeFocus,
                promptReason: find(panel, "ai-prompt").focusReason,
                model: service.selectedModel });
        }
    }
    function find(item, name) {
        if (item.objectName === name) return item;
        for (const child of item.children || []) {
            const found = find(child, name);
            if (found) return found;
        }
        return null;
    }
}
