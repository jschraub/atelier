import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import "." as Atelier
import "Focus.js" as Focus

ShellRoot {
    QtObject {
        id: fake
        property var aiService: service
        property string panel: "ai"
        function close() { fake.panel = ""; }
    }
    Atelier.AIService { id: service; shell: fake }
    FloatingWindow {
        id: window
        implicitWidth: 820; implicitHeight: 760
        color: Atelier.Theme.panel
        Flickable {
            id: viewport
            anchors { fill: parent; margins: 20 }
            contentWidth: width; contentHeight: Math.max(height, panel.implicitHeight); clip: true
            Atelier.AIPanel { id: panel; width: viewport.width; height: viewport.contentHeight; shell: fake }
        }
        TestCase { id: keyboard; when: false }
        Shortcut { sequence: "Escape"; onActivated: if (!panel.dismiss()) fake.close(); autoRepeat: false }
    }
    IpcHandler {
        target: "test"
        function prepare(question: string, submit: bool): void {
            fake.panel = "ai";
            service.prepare("ask", question, "", submit, null);
        }
        function close(): void { fake.close(); }
        function refresh(): void { service.refresh(); }
        function key(sequence: string): void {
            window.contentItem.Window.window.requestActivate(); keyboard.keySequence(sequence);
        }
        function focusControl(name: string): void {
            const item = find(panel, name);
            if (item) { item.forceActiveFocus(Qt.TabFocusReason); Focus.reveal(item); }
        }
        function ask(): void { service.submitAsk(); }
        function launchAlternate(): void { service.prepare("ask", "Separate question", "", true, service.models[1]); }
        function loadOther(): void { service.send("load", { id: "sesOther" }); }
        function edit(question: string): void { service.editAsk(question); }
        function oversized(): bool {
            const text = "x".repeat(150000);
            service.editAsk(text);
            service.submitAsk();
            const retained = !service.askBusy && service.draft === text && service.message.includes("too large");
            service.editAsk("");
            return retained;
        }
        function newQuestion(): void { service.newQuestion(); }
        function compose(question: string): void {
            service.mode = "work";
            service.selectedSession = service.sessions[0];
            panel.editWork(question);
        }
        function sendWork(): void { panel.sendWork(); }
        function wrongTarget(): void {
            service.work("prompt", { id: "sesOther", prompt: service.workDraft.text });
        }
        function status(): string {
            return JSON.stringify({ started: service.started, initialized: service.initialized,
                connected: service.connected, busy: service.askBusy, chat: service.chat,
                draft: service.draft, pending: service.pendingSubmit, message: service.message,
                workDraft: service.workDraft.text, workBusy: service.workBusy,
                workOwner: service.workDraft.sessionId, canSendWork: panel.canSendWork,
                refreshing: service.refreshing, canAsk: service.canAsk,
                issue: service.actionIssue || service.connectionIssue,
                live: service.liveState, restoring: service.restoreChatID,
                mode: service.mode, history: service.history, historyBusy: service.historyBusy, plan: service.historyPlan,
                historySelected: find(panel, "ai-history-panel").selectedID,
                retentionDays: service.retentionDays,
                visibleText: collectText(panel) });
        }
    }
    function collectText(item) {
        if (!item.visible) return [];
        let values = typeof item.text === "string" ? [item.text] : [];
        for (const child of item.children || []) values = values.concat(collectText(child));
        return values;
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
