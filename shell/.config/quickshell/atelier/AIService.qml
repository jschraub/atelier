import QtQuick
import Quickshell.Io
import "AIState.js" as AI

QtObject {
    id: root
    required property var shell
    property var bridge: AI.initial()
    readonly property var catalog: bridge.catalog
    readonly property bool started: bridge.started
    readonly property bool initialized: bridge.initialized
    readonly property bool connected: catalog.connected
    readonly property bool refreshing: !!AI.pending(bridge, "refresh")
    readonly property bool stale: !!catalog.stale
    readonly property string liveState: bridge.live
    readonly property string lastSynced: catalog.checkedAt
    readonly property var connectionIssue: catalog.issue
    property var actionIssue: null
    property string messageKind: "info"
    property string mode: "ask"
    property var askDraft: null
    readonly property string draft: askDraft?.text || ""
    readonly property bool newAskDraft: !!askDraft && !askDraft.sessionId
    property var workDraft: ({ text: "", sessionId: "" })
    property string filter: ""
    property var selectedModel: null
    readonly property var defaultModel: catalog.defaultModel
    property var preferredModel: null
    property bool allowWeb: true
    property bool settingsAllowWeb: true
    property int retentionDays: 0
    property int settingsRetentionDays: 0
    property var history: ({ items: [], more: false, limited: false, filter: "active", checkedAt: "" })
    property var historyPlan: null
    readonly property bool historyBusy: !!AI.pending(bridge, "history")
    property bool refreshHistory: false
    property var selectedSession: null
    readonly property var models: catalog.models
    readonly property var providers: catalog.providers
    readonly property var projects: catalog.projects
    readonly property var sessions: catalog.sessions
    readonly property var asks: catalog.asks
    property var chat: ({ messages: [] })
    readonly property bool askBusy: !!AI.pending(bridge, "ask")
    readonly property bool workBusy: !!AI.pending(bridge, "work")
    property string message: ""
    readonly property bool moreSessions: !!catalog.more
    readonly property bool attentionComplete: catalog.attentionComplete !== false
    property int sequence: 0
    readonly property int loadRequest: AI.pending(bridge, "load")?.id || 0
    readonly property int cancelRequest: AI.pending(bridge, "cancel")?.id || 0
    property string restoreChatID: ""
    property string disconnectReason: ""
    signal workFinished(string action, bool ok)
    readonly property bool pendingSubmit: !!pendingLaunch
    property var pendingLaunch: null
    readonly property var askModel: askDraft?.model || selectedModel
    readonly property var activeModel: askModel || defaultModel
    readonly property bool modelAvailable: AI.modelIndex(models, activeModel) >= 0
    readonly property bool canAsk: !askBlocker
    readonly property bool canWork: started && initialized && connected && !refreshing && !historyBusy
    readonly property string statusLabel: !started ? "AI bridge offline" : refreshing ? "Checking OpenCode…"
        : !initialized ? "AI settings unavailable" : !connected ? "OpenCode unavailable"
        : !models.length ? "No models available" : "OpenCode connected"
    readonly property string askBlocker: !started ? "Reconnect the AI bridge before sending."
        : !initialized ? "Refresh to load AI settings before sending."
        : refreshing ? "Checking the service. Your draft is kept."
        : historyBusy ? "Wait for the history action. Your draft is kept."
        : !connected ? "Start or refresh OpenCode before asking. No question was queued."
        : restoreChatID || loadRequest ? "Loading the conversation. Start a new conversation if it cannot be restored."
        : askDraft?.sessionId && askDraft.sessionId !== chat.id ? "Reopen the original conversation or choose New conversation to move this draft."
        : !modelAvailable ? (chat.id ? "This conversation's model is unavailable. Start a new conversation to choose another."
            : "Choose an available model, or connect a provider in Settings.") : ""
    readonly property string targetLabel: (askModel ? "OpenCode   " + askModel.providerID + " / " + (askModel.name || askModel.id)
        : defaultModel ? "OpenCode default   " + defaultModel.providerID + " / " + (defaultModel.name || defaultModel.id) : "OpenCode default (start or refresh to discover)")
        + (allowWeb ? "   Web access when needed" : "   Web access disabled")
    function begin() { if (!worker.running) { disconnectReason = ""; worker.running = true; } }
    function refresh(reloadHistory) {
        if (reloadHistory !== false && mode === "history") refreshHistory = true;
        if (!started) { begin(); return; }
        if (refreshing) return;
        send(initialized ? "refresh" : "init");
    }
    function startService() {
        if (!started || refreshing) return;
        refreshHistory = mode === "history";
        send("start");
    }
    function newQuestion() {
        if (askBusy || historyBusy || loadRequest || !connected) return;
        pendingLaunch = null; restoreChatID = "";
        send("new"); // Keep an unsent draft. This only changes the conversation.
    }
    function openHistory() {
        if (!canWork) { refreshHistory = true; refresh(); return; }
        historyAction("history-list", { reset: true, filter: history.filter });
    }
    function historyAction(action, extra) {
        if (historyBusy || !canWork) return;
        if (action !== "history-list" && (askBusy || workBusy || loadRequest || restoreChatID)) {
            message = "Finish the current AI action before changing history."; messageKind = "error"; return;
        }
        actionIssue = null; message = ""; messageKind = "info";
        send(action, extra);
    }
    function cancelHistoryPlan() {
        if (historyBusy || !historyPlan) return;
        historyPlan = null;
        if (started) send("history-cancel");
    }
    function interruptAsk() {
        if (askBusy && connected && !cancelRequest) send("cancel");
    }
    function failConnection(reason) {
        if (!askDraft) askDraft = AI.pending(bridge, "ask")?.draft || null;
        pendingLaunch = null; historyPlan = null; refreshHistory = false;
        bridge = AI.disconnected(bridge);
        message = reason; messageKind = "error";
        actionIssue = { code: "bridge-offline", recovery: "refresh", message: reason };
    }
    function send(action, extra) {
        if (!started) { message = "AI bridge is starting or unavailable. No action was queued."; return 0; }
        if (action === "load" && askBusy) return 0;
        const id = sequence + 1;
        const snapshot = action === "ask" ? Object.assign({}, askDraft, { model: extra.model })
            : action === "prompt" ? workDraft : null;
        const next = AI.begin(bridge, id, action, snapshot);
        if (!next) return 0;
        const line = JSON.stringify(Object.assign({}, extra, { action, requestId: id }));
        // The bridge drops oversized lines before decoding the request ID.
        if (line.length > 150000) {
            message = "AI request is too large. Shorten the draft before sending.";
            messageKind = "error";
            return 0;
        }
        sequence = id;
        bridge = next;
        worker.write(line + "\n");
        return id;
    }
    function editAsk(text) {
        pendingLaunch = null;
        askDraft = AI.editAsk(askDraft, text, chat.id, selectedModel);
    }
    function chooseModel(model) {
        selectedModel = model;
        if (mode === "ask" && askDraft) askDraft = Object.assign({}, askDraft, { model });
    }
    function prepare(tab, value, query, submit, model) {
        mode = tab; filter = query || "";
        if (model) selectedModel = model;
        if (value) askDraft = AI.editAsk(null, value, submit ? "" : chat.id, selectedModel);
        if (!actionIssue) message = "";
        pendingLaunch = submit && value?.trim() ? askDraft : null;
        begin();
        if (initialized && pendingSubmit) submitPrepared();
    }
    readonly property bool opened: shell.panel === "ai"
    onOpenedChanged: {
        if (!opened) {
            pendingLaunch = null;
            cancelHistoryPlan();
        }
        if (started) send("visible", { visible: opened });
    }
    function submitPrepared() {
        if (!pendingLaunch || !opened || refreshing || !initialized) return;
        const current = pendingLaunch === askDraft;
        pendingLaunch = null;
        if (!current) return;
        restoreChatID = "";
        submitAsk();
    }
    function submitAsk() {
        if (askBusy || !draft.trim()) return;
        if (!canAsk) { message = askBlocker; messageKind = "error"; return; }
        message = ""; actionIssue = null; messageKind = "info";
        if (send("ask", { prompt: draft, model: activeModel, fresh: newAskDraft,
                          sessionId: askDraft.sessionId })) askDraft = null;
    }
    function work(action, extra) {
        if (workBusy) return;
        if (action === "prompt" && (mode !== "work" || !workDraft.text.trim()
                || extra.prompt !== workDraft.text || extra.id !== workDraft.sessionId
                || !AI.workDestination(workDraft, selectedSession, sessions))) {
            message = "Select a session for these instructions before sending.";
            messageKind = "error";
            return;
        }
        if (!canWork) { message = "Refresh the OpenCode connection first. No work action was queued."; messageKind = "error"; return; }
        message = ""; actionIssue = null; messageKind = "info";
        send(action, extra);
    }
    function receive(line) {
        try {
            const event = JSON.parse(line), data = event.data;
            switch (event.type) {
            case "preferences":
                preferredModel = data.model;
                allowWeb = data.allowWeb !== false;
                settingsAllowWeb = allowWeb;
                retentionDays = data.retentionDays || 0;
                settingsRetentionDays = retentionDays;
                if (!initialized) {
                    selectedModel = data.model;
                    bridge = Object.assign({}, bridge, { initialized: true });
                }
                break;
            case "catalog":
                bridge = AI.withCatalog(bridge, data);
                if (selectedSession) selectedSession = sessions.find(s => s.id === selectedSession.id) || selectedSession;
                if (!connected) pendingLaunch = null;
                if (data.message && !actionIssue) { message = data.message; messageKind = "error"; }
                else if (connected && !actionIssue) { message = ""; messageKind = "info"; }
                break;
            case "chat":
                if (!data || !Array.isArray(data.messages)) throw new Error("Invalid conversation");
                if (!data.id && restoreChatID) break;
                chat = data;
                selectedModel = data.model || preferredModel;
                break;
            case "selected-session": selectedSession = data; break;
            case "ask-history":
                if (!data || !Array.isArray(data.items)) throw new Error("Invalid history");
                history = data;
                break;
            case "ask-history-plan":
                if (data && (!opened || mode !== "history")) {
                    historyPlan = null; send("history-cancel");
                } else historyPlan = data;
                break;
            case "live-status": bridge = Object.assign({}, bridge, { live: data.state }); break;
            case "notice": message = data.message; messageKind = data.level || "info"; break;
            // Only a matching result ends a request, never an uncorrelated busy event.
            case "result": finish(data); break;
            }
        } catch (error) {
            disconnectReason = "Invalid AI response. Drafts were kept. Reconnect to inspect the session; no prompt was retried.";
            failConnection(disconnectReason); worker.running = false;
        }
    }
    function finish(result) {
        const completion = AI.complete(bridge, result);
        if (!completion) return;
        bridge = completion.state;
        const request = completion.request;
        if (request.group === "work") {
            if (request.action === "prompt") workDraft = AI.completedWork(workDraft, request.draft, result.ok);
            workFinished(request.action, !!result.ok);
        }
        if (!result.ok) {
            if (request.group === "ask" && !askDraft) askDraft = request.draft;
            if (request.group === "history") historyPlan = null;
            pendingLaunch = null;
            message = result.message; messageKind = "error";
            actionIssue = result.issue || { code: "action-failed", recovery: "refresh", message: result.message };
            return;
        }
        if (request.action === "load") restoreChatID = "";
        if (request.action === "new") {
            if (askDraft) askDraft = Object.assign({}, askDraft, { sessionId: "" });
            actionIssue = null; message = "New conversation ready. Your draft was kept."; messageKind = "info";
        }
        if (request.group === "refresh") afterRefresh();
    }
    function afterRefresh() {
        if (!connected) { pendingLaunch = null; return; }
        if (actionIssue?.code === "bridge-offline") {
            actionIssue = null; message = "Reconnected. No question or work action was resubmitted."; messageKind = "info";
        }
        if (pendingLaunch) Qt.callLater(root.submitPrepared);
        else if (!askBusy && (restoreChatID || mode === "ask" && chat.id))
            send("load", { id: restoreChatID || chat.id });
        if (mode === "history" && (refreshHistory || !history.checkedAt) && !historyBusy) {
            refreshHistory = false;
            historyAction("history-list", { reset: true, filter: history.filter });
        }
    }
    property Process worker: Process {
        command: ["node", Qt.resolvedUrl("ai_bridge.mjs").toString().replace("file://", "")]
        stdinEnabled: true
        onStarted: {
            root.bridge = Object.assign({}, root.bridge, { started: true });
            root.restoreChatID = root.chat.id || "";
            root.refreshHistory = root.mode === "history";
            root.send("init");
            root.send("visible", { visible: root.opened });
        }
        stdout: SplitParser { onRead: line => root.receive(line) }
        stderr: SplitParser { onRead: root.message = "AI bridge encountered an error. No request was retried." }
        onExited: {
            root.failConnection(root.disconnectReason || "AI bridge stopped. Drafts were kept. Refresh to reconnect; no request will be replayed. OpenCode work may still be running.");
        }
    }
    property Timer refreshTimer: Timer {
        interval: 15000; repeat: true
        running: root.started && root.opened
        onTriggered: if (!root.refreshing) root.refresh(false)
    }
    property Timer readWatchdog: Timer {
        interval: 45000
        running: root.refreshing || !!root.loadRequest
        onTriggered: {
            root.disconnectReason = "AI status timed out. Drafts were kept. Reconnect to inspect OpenCode; no action was replayed.";
            root.failConnection(root.disconnectReason); worker.running = false;
        }
    }
}
