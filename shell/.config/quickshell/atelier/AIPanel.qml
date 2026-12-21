import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import "Focus.js" as Focus
import "AIState.js" as AI

AdaptivePanel {
    id: root
    required property var shell
    readonly property var service: shell.aiService
    component ActionGroups: GridLayout {
        required property Item leading
        required property Item trailing
        // Fixed-size buttons must not constrain the width used to decide
        // whether both groups fit, especially when resizing in either direction.
        Layout.minimumWidth: 0
        Layout.maximumWidth: Number.POSITIVE_INFINITY
        columns: width >= leading.implicitWidth + trailing.implicitWidth + columnSpacing ? 2 : 1
    }
    readonly property bool needsDestination: !!service.workDraft.text.trim()
        && !AI.workDestination(service.workDraft, service.selectedSession, filtered)
    readonly property bool canSendWork: service.mode === "work" && !creating && service.canWork && !service.workBusy
        && !!service.workDraft.text.trim() && !needsDestination
    function editWork(text) {
        service.workDraft = AI.editWork(service.workDraft, text, service.selectedSession);
    }
    function selectWork(session) {
        service.selectedSession = session;
        service.workDraft = AI.selectWork(service.workDraft, session.id);
    }
    function sendWork() {
        if (canSendWork) service.work("prompt", { id: service.workDraft.sessionId, prompt: service.workDraft.text });
    }
    readonly property var issue: service.actionIssue || service.connectionIssue || null
    property bool creating: false
    property string workSearch: service.filter
    readonly property var filtered: service.sessions.filter(s =>
        (s.title + " " + s.directory).toLowerCase().includes(workSearch.toLowerCase()))
    onFilteredChanged: Qt.callLater(() => {
        const selected = service.selectedSession;
        const owner = service.workDraft.sessionId;
        const next = root.filtered.find(s => s.id === (owner || selected?.id)) || (owner ? null : root.filtered[0] || null);
        service.selectedSession = next;
        workList.currentIndex = next ? root.filtered.findIndex(s => s.id === next.id) : -1;
    })
    spacing: 10
    function focusInitial() {
        if (service.mode === "work") workFilter.forceActiveFocus(Qt.TabFocusReason);
        else if (service.mode === "ask") prompt.forceActiveFocus(Qt.TabFocusReason);
        else if (service.mode === "history") historyPanel.focusInitial();
        else settingsButton.forceActiveFocus(Qt.TabFocusReason);
    }
    Connections {
        target: root.service
        function onModeChanged() {
            root.pinned = null;
            if (root.service.mode === "history") root.service.openHistory();
            else root.service.cancelHistoryPlan();
            if (root.service.mode === "ask" && root.service.chat.model)
                root.service.selectedModel = root.service.chat.model;
            Qt.callLater(root.focusInitial);
        }
        function onWorkFinished(action, ok) {
            if (action === "create" && ok) {
                root.creating = false; root.workSearch = ""; Qt.callLater(root.focusInitial);
            }
        }
    }
    function dismiss() {
        if (pinned) { pinned = null; return true; }
        if (service.mode === "history" && service.historyPlan && !service.historyBusy) {
            service.cancelHistoryPlan(); return true;
        }
        if (!creating || service.mode !== "work") return false;
        creating = false;
        focusInitial();
        return true;
    }
    Shortcut { sequence: "Alt+A"; onActivated: { service.mode = "ask"; root.focusInitial(); } }
    Shortcut { sequence: "Alt+W"; onActivated: { service.mode = "work"; root.focusInitial(); } }
    Shortcut { sequence: "Alt+H"; onActivated: { service.mode = "history"; root.focusInitial(); } }
    Shortcut { sequence: "Ctrl+L"; onActivated: root.focusInitial() }
    Shortcut { sequence: "Ctrl+Return"; onActivated: {
        if (service.mode === "ask" && sendAsk.enabled) service.submitAsk();
        else root.sendWork();
    } autoRepeat: false }
    PanelHeader {
        title: ({ ask: "AI Ask", work: "AI Work", history: "Ask history", settings: "AI settings" })[service.mode] || "AI"
        refreshName: "ai-refresh"
        refreshLabel: service.started ? "Refresh status without resending prompts" : "Reconnect to OpenCode"
        busy: service.refreshing
        onRefreshRequested: service.refresh()
        InfoButton {
            id: about
            panel: root
            objectName: "ai-info"
            Accessible.name: "About this view"
            detail: service.mode === "work" ? "Work runs in the selected project under OpenCode permissions. Closing the panel leaves work running. Resolve approvals in OpenCode."
                : service.mode === "history" ? "Search checks loaded titles and session IDs. Open a conversation to load its messages. Cleanup always requires review."
                : service.mode === "settings" ? "OpenCode manages provider credentials. Saving defaults changes future questions. It never deletes history."
                : "OpenCode stores conversations. Ask cannot read project files, the clipboard or desktop tools. Start a new conversation to change models."
        }
    }
    HintText { visible: about.selected; text: about.detail }
    ActionGroups {
        id: navigation
        Layout.fillWidth: true
        leading: tabs; trailing: connection
        RowLayout {
            id: tabs
            readonly property bool shortcuts: navigation.width >= 440
            ActionButton { text: "Ask"; selected: service.mode === "ask"; Accessible.selected: selected; showShortcut: tabs.shortcuts; hintShortcut: "Alt+A"; onClicked: { service.mode = "ask"; root.focusInitial(); } }
            ActionButton { text: "Work"; selected: service.mode === "work"; Accessible.selected: selected; showShortcut: tabs.shortcuts; hintShortcut: "Alt+W"; onClicked: { service.mode = "work"; root.focusInitial(); } }
            ActionButton {
                objectName: "ai-history"; text: "History"; selected: service.mode === "history"
                Accessible.selected: selected; showShortcut: tabs.shortcuts; hintShortcut: "Alt+H"; onClicked: service.mode = "history"
            }
            ActionButton { id: settingsButton; objectName: "ai-settings"; text: "Settings"; selected: service.mode === "settings"; Accessible.selected: selected; onClicked: service.mode = "settings" }
        }
        RowLayout {
            id: connection
            Layout.alignment: navigation.columns === 1 ? Qt.AlignLeft : Qt.AlignRight
            Label {
                objectName: "ai-connection-status"
                text: service.statusLabel + (service.stale ? " · cached results" : "")
                color: service.connected && service.models.length ? Theme.good : service.connected ? Theme.accent : Theme.muted
                font.pixelSize: Theme.supportSize
            }
            Label {
                text: service.lastSynced ? "· " + Qt.formatDateTime(new Date(service.lastSynced), "HH:mm") : ""
                color: Theme.muted; font.pixelSize: Theme.supportSize
            }
        }
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
    Label {
        visible: service.connected && service.liveState === "disconnected"
        text: "Live updates paused. Refresh to resync; prompts are never replayed."
        color: Theme.accent; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.WordWrap; elide: Text.ElideNone
    }
    Rectangle {
        visible: !!service.message || !service.connected
        Layout.fillWidth: true; implicitHeight: recovery.implicitHeight + 24
        color: Theme.raised; radius: 7; border.color: Theme.line
        ColumnLayout {
            id: recovery
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 8
            Label {
                objectName: "ai-recovery-message"
                text: service.message || (root.issue ? root.issue.message : "Connect to OpenCode to discover models and sessions. Your drafts stay here.")
                color: service.messageKind === "error" ? Theme.dangerText : Theme.muted
                Layout.fillWidth: true; wrapMode: Text.Wrap; elide: Text.ElideNone
            }
            RowLayout {
                visible: !!root.issue && (["setup", "connect", "settings"].includes(root.issue.recovery) || !service.started)
                ActionButton {
                    objectName: "ai-review-setup"
                    text: "Review AI setup…"; visible: !!root.issue && (root.issue.recovery === "setup" || !service.started)
                    onClicked: shell.open("updates", shell.menuScreen)
                }
                ActionButton {
                    text: "Connect provider…"; visible: !!root.issue && root.issue.recovery === "connect"
                    enabled: service.started; onClicked: service.send("connect")
                }
                ActionButton {
                    text: "Choose model"; visible: !!root.issue && root.issue.recovery === "settings"
                    onClicked: service.mode = "settings"
                }
            }
        }
    }
    ModelPicker {
        objectName: "ai-model"
        visible: ["ask", "settings"].includes(service.mode)
        defaultLabel: "OpenCode default"
        models: service.models
        choice: service.mode === "settings" ? service.selectedModel : service.askModel
        enabled: service.canWork && !service.askBusy && !service.loadRequest
            && (!service.chat.messages.length || service.newAskDraft || service.mode === "settings")
        Accessible.name: "Ask model"
        Accessible.description: service.chat.messages.length && !service.newAskDraft && service.mode !== "settings"
            ? "This conversation keeps its model. Start a new conversation to change it."
            : "Choose a model without submitting a question. Alt+Down opens the list."
        onChosen: selection => service.chooseModel(selection)
    }
    AskSettingsPanel {
        visible: service.mode === "settings"
        Layout.fillWidth: true; Layout.fillHeight: true
        service: root.service
    }
    AskHistoryPanel {
        id: historyPanel
        objectName: "ai-history-panel"
        visible: service.mode === "history"
        Layout.fillWidth: true; Layout.fillHeight: true
        service: root.service
    }
    ColumnLayout {
        visible: service.mode === "ask"
        Layout.fillWidth: true; Layout.fillHeight: true; spacing: 10
        RowLayout {
            Layout.fillWidth: true
            HintText { text: service.targetLabel; font.pixelSize: 12 }
            ActionButton {
                objectName: "ai-new-conversation"; text: "New conversation"
                enabled: service.connected && !service.askBusy && !service.historyBusy && !service.loadRequest
                hint: "Start a separate conversation without discarding your draft"
                onClicked: service.newQuestion()
            }
        }
        PanelList {
            id: conversation
            minimumHeight: 135; maximumHeight: 300; emptyHeight: 100
            spacing: 12
            model: service.chat.messages
            property bool followTail: true
            onMovementEnded: followTail = atYEnd
            onContentHeightChanged: if (followTail) Qt.callLater(() => conversation.positionViewAtEnd())
            delegate: ColumnLayout {
                required property var modelData
                width: conversation.width - 12; spacing: 4
                Label { text: modelData.role === "user" ? "You" : "Answer"; color: modelData.role === "user" ? Theme.muted : Theme.accent; font.pixelSize: Theme.secondarySize; font.weight: Font.DemiBold }
                Controls.TextArea {
                    Layout.fillWidth: true
                    text: modelData.text; readOnly: true; selectByMouse: true
                    wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText
                    color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.bodySize
                    selectionColor: Theme.accent; selectedTextColor: Theme.background
                    background: null
                    Accessible.name: modelData.role === "user" ? "Your question" : "AI answer"
                }
            }
            EmptyState {
                anchors.centerIn: parent; visible: conversation.count === 0
                title: service.loadRequest ? "Loading conversation…" : "Start a conversation"
                detail: "Ask has no access to project files, the clipboard or desktop tools."
                width: parent.width
            }
        }
        ActionButton {
            visible: conversation.count > 0 && !conversation.atYEnd
            text: "Latest message ↓"
            onClicked: { conversation.followTail = true; conversation.positionViewAtEnd(); }
        }
        HintText {
            visible: service.newAskDraft && !!service.chat.id
            text: "This draft starts a new conversation."
        }
        Controls.ScrollView {
            Layout.fillWidth: true; Layout.preferredHeight: 94
            clip: true
            Controls.ScrollBar.horizontal.policy: Controls.ScrollBar.AlwaysOff
            Controls.ScrollBar.vertical: ScrollHandle {}
            TextEditor {
                id: prompt
                objectName: "ai-prompt"
                text: service.draft
                onTextChanged: if (activeFocus && text !== service.draft) service.editAsk(text)
                placeholderText: "Ask a question…"
                Accessible.name: "AI question"
                Keys.onEscapePressed: event => { if (!event.isAutoRepeat && !root.dismiss()) shell.close(); }
            }
        }
        Label {
            visible: !!service.askBlocker && !service.askBusy
            text: service.askBlocker; color: Theme.muted; font.pixelSize: 12
            Layout.fillWidth: true; wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
        ActionGroups {
            Layout.fillWidth: true
            leading: askActions; trailing: openChat
            RowLayout {
                id: askActions
                ActionButton {
                    id: sendAsk
                    primary: true
                    disabledHint: service.askBusy ? "An answer is in progress." : service.askBlocker || "Enter a question first."
                    text: service.askBusy ? "Thinking…" : "Ask"
                    objectName: "ai-send"
                    enabled: service.canAsk && !service.askBusy && service.draft.trim().length > 0
                    showShortcut: true; hintShortcut: "Ctrl+Enter"; onClicked: service.submitAsk()
                }
                ActionButton {
                    objectName: "ai-interrupt"
                    text: service.cancelRequest ? "Interrupting…" : "Interrupt"; visible: service.askBusy
                    enabled: service.connected && !service.cancelRequest; onClicked: service.interruptAsk()
                }
            }
            ActionButton {
                id: openChat
                objectName: "ai-open-chat"
                Layout.alignment: Qt.AlignRight
                text: "Open in OpenCode ↗"; visible: !!service.chat.id
                enabled: service.canWork && !service.workBusy
                onClicked: service.work("open", { id: service.chat.id })
            }
        }
        SelectField {
            visible: service.asks.length > 0
            Layout.fillWidth: true; model: service.asks; textRole: "title"; currentIndex: -1
            enabled: service.canWork && !service.askBusy && !service.loadRequest
            Accessible.name: "Recent Ask conversations"
            displayText: "Resume a recent Ask conversation"
            onActivated: index => service.send("load", { id: service.asks[index].id })
        }
        HintText {
            visible: !!service.chat.truncated
            text: "Some messages are shortened or omitted. Open OpenCode for the full conversation."
        }
    }
    ColumnLayout {
        visible: service.mode === "work"
        Layout.fillWidth: true; Layout.fillHeight: true; spacing: 10
        RowLayout {
            Layout.fillWidth: true
            SearchField {
                id: workFilter
                Layout.fillWidth: true; placeholderText: "Find an OpenCode session…"
                text: root.workSearch
                onTextChanged: if (activeFocus) root.workSearch = text
                Keys.onDownPressed: Focus.row(workList, workList.currentIndex + 1)
                Keys.onUpPressed: Focus.row(workList, workList.currentIndex - 1)
                Keys.onReturnPressed: event => {
                    if (!event.isAutoRepeat && !root.creating && service.canWork && !service.workBusy && root.filtered[workList.currentIndex])
                        service.work("open", { id: root.filtered[workList.currentIndex].id });
                }
            }
            ActionButton { text: root.creating ? Icons.back + " Back" : "New work"; enabled: !service.workBusy; onClicked: root.creating = !root.creating }
        }
        WorkCreationForm {
            visible: root.creating
            Layout.fillWidth: true
            service: root.service
        }
        PanelList {
            id: workList
            objectName: "ai-work-list"
            visible: !root.creating
            rowHeight: 64; minimumHeight: 118; maximumHeight: 320; emptyHeight: 115
            model: root.filtered; currentIndex: 0; spacing: 5
            onCurrentIndexChanged: if (root.filtered[currentIndex]) service.selectedSession = root.filtered[currentIndex]
            delegate: SessionRow {
                objectName: "ai-work-session-" + modelData.id
                selected: service.selectedSession?.id === modelData.id
                status: modelData.status
                statusColor: status === "Needs attention" || status === "Failed" ? Theme.dangerText
                    : status === "Working" ? Theme.accent : Theme.muted
                directory: true
                detail: modelData.directory
                Accessible.description: modelData.status + ". " + modelData.directory
                onClicked: { workList.currentIndex = index; root.selectWork(modelData); }
            }
            EmptyState {
                anchors.centerIn: parent; width: parent.width; visible: workList.count === 0
                title: !service.connected ? "Reconnect to check work sessions" : root.workSearch ? "No matching sessions" : "No work sessions yet"
                detail: root.workSearch ? "Search by title or project directory." : "New work creates a session without sending instructions."
            }
        }
        HintText {
            visible: !root.creating && root.needsDestination
            text: "Draft kept. Select a session to use these instructions, then press Send."
        }
        Label {
            visible: !root.creating && !!service.selectedSession && !root.needsDestination
            Layout.fillWidth: true; color: Theme.muted; font.pixelSize: Theme.secondarySize; wrapMode: Text.Wrap; elide: Text.ElideNone
            text: service.selectedSession ? "Send to: " + service.selectedSession.title + "   " + service.selectedSession.status
                + (service.selectedSession.model ? "   " + service.selectedSession.model.providerID + " / " + service.selectedSession.model.id : "") : ""
        }
        Controls.ScrollView {
            Layout.fillWidth: true; Layout.preferredHeight: 80; visible: !root.creating; clip: true
            Controls.ScrollBar.horizontal.policy: Controls.ScrollBar.AlwaysOff
            Controls.ScrollBar.vertical: ScrollHandle {}
            TextEditor {
                objectName: "ai-work-prompt"
                placeholderText: "Instructions for the selected session…"
                text: service.workDraft.text; Accessible.name: "OpenCode session instructions"
                onTextChanged: if (activeFocus && text !== service.workDraft.text) root.editWork(text)
            }
        }
        ActionGroups {
            Layout.fillWidth: true
            leading: sendWorkButton; trailing: sessionActions
            visible: !root.creating
            ActionButton {
                id: sendWorkButton
                objectName: "ai-work-send"
                text: service.workBusy ? "Working…" : "Send"; enabled: root.canSendWork
                primary: true; showShortcut: true; hintShortcut: "Ctrl+Enter"
                disabledHint: !service.canWork ? "Connect to OpenCode first." : service.workBusy ? "Wait for the current request." : root.needsDestination ? "Select a session first." : "Enter instructions first."
                onClicked: root.sendWork()
            }
            RowLayout {
                id: sessionActions
                Layout.alignment: Qt.AlignRight
                ActionButton { text: "Open in OpenCode ↗"; enabled: service.canWork && !!service.selectedSession && !service.workBusy; onClicked: service.work("open", { id: service.selectedSession.id }) }
                ActionButton {
                    text: "Interrupt"; dangerous: true
                    disabledHint: "Choose an active session to interrupt."
                    enabled: service.canWork && !!service.selectedSession && ["Working", "Needs attention"].includes(service.selectedSession.status) && !service.workBusy
                    onClicked: service.work("interrupt", { id: service.selectedSession.id })
                }
            }
        }
        Label {
            Layout.fillWidth: true; color: Theme.muted; font.pixelSize: 11; wrapMode: Text.WordWrap; elide: Text.ElideNone
            text: "Closing this panel leaves work running. Resolve approvals in OpenCode. Interrupt does not undo edits."
                + (service.moreSessions ? "\nShowing the latest 100 sessions. Older sessions remain in OpenCode." : "")
                + (!service.attentionComplete ? "\nSome attention status could not be read. Open OpenCode to check." : "")
        }
    }
    ActionButton {
        text: "Start OpenCode"; visible: !service.connected && !!root.issue && root.issue.recovery === "start"
        enabled: service.started && !service.refreshing; onClicked: service.startService()
    }
    Label { Layout.fillWidth: true; text: "Ctrl+L  Focus     Tab / Shift+Tab  Controls     Esc  Back / close"; color: Theme.good; font.pixelSize: Theme.shortcutSize; wrapMode: Text.WordWrap }
}
