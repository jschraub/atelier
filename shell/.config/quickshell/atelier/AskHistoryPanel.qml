import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import "Focus.js" as Focus

ColumnLayout {
    id: root
    required property var service
    property string query: ""
    property string selectedID: ""
    readonly property var history: service.history
    readonly property var filtered: (history.items || []).filter(item =>
        (item.title + " " + item.id).toLowerCase().includes(query.toLowerCase()))
    readonly property var selected: filtered.find(item => item.id === selectedID) || null
    readonly property bool idle: service.canWork && !service.historyBusy && !service.askBusy
        && !service.workBusy && !service.loadRequest && !service.restoreChatID
    readonly property bool reviewing: !!service.historyPlan
    readonly property string unavailable: !selected ? "Select a conversation first." : !selected.managed
        ? "Manage this conversation in OpenCode." : selected.active ? "Wait for this conversation to finish." : "Wait for OpenCode to finish the current request."
    onReviewingChanged: Qt.callLater(() => {
        if (!visible) return;
        if (reviewing) cancelReview.forceActiveFocus(Qt.TabFocusReason);
        else focusInitial();
    })
    onFilteredChanged: {
        if (!filtered.some(item => item.id === selectedID)) selectedID = selectedID ? "" : filtered.length ? filtered[0].id : "";
        Qt.callLater(() => list.currentIndex = root.filtered.findIndex(item => item.id === root.selectedID));
    }
    onSelectedIDChanged: Qt.callLater(() => list.currentIndex = root.filtered.findIndex(item => item.id === root.selectedID))
    spacing: 10
    function focusInitial() { search.forceActiveFocus(Qt.TabFocusReason); }
    function resume() {
        if (!idle || !selected || !selected.managed) return;
        service.send("load", { id: selected.id });
        service.mode = "ask";
    }
    function date(value) { return value ? Qt.formatDateTime(new Date(value), "d MMM yyyy HH:mm") : "Date unavailable"; }
    RowLayout {
        visible: !root.reviewing
        Layout.fillWidth: true
        SearchField {
            id: search
            objectName: "ask-history-search"
            Layout.fillWidth: true
            placeholderText: "Search loaded titles or session IDs…"
            text: root.query
            enabled: !root.reviewing
            onTextChanged: if (activeFocus) root.query = text
            Keys.onReturnPressed: event => { if (!event.isAutoRepeat) root.resume(); }
            Keys.onDownPressed: Focus.row(list, Math.max(0, list.currentIndex + 1))
            Keys.onUpPressed: Focus.row(list, list.currentIndex - 1)
        }
        SelectField {
            objectName: "ask-history-filter"
            Layout.preferredWidth: 145
            model: [{ label: "Recent", value: "active" }, { label: "Archived", value: "archived" },
                    { label: "All", value: "all" }]
            textRole: "label"
            currentIndex: ["active", "archived", "all"].indexOf(history.filter)
            enabled: service.canWork && !service.historyBusy && !root.reviewing
            Accessible.name: "Ask archive filter"
            onActivated: index => service.historyAction("history-list", { reset: true, filter: model[index].value })
        }
    }
    HintText {
        visible: !root.reviewing
        text: (root.query ? root.filtered.length + " of " : "") + (history.items || []).length + " loaded · Titles only · Stored in OpenCode"
            + (history.checkedAt ? " · Read at " + Qt.formatDateTime(new Date(history.checkedAt), "HH:mm") : "")
    }
    ListView {
        id: list
        objectName: "ask-history-list"
        visible: !root.reviewing
        Layout.fillWidth: true; Layout.fillHeight: true
        Layout.preferredHeight: count ? Math.min(340, count * 69 - spacing) : 116
        model: root.filtered; clip: true; spacing: 5
        currentIndex: root.filtered.findIndex(item => item.id === root.selectedID)
        Controls.ScrollBar.vertical: ScrollHandle {}
        delegate: ActionButton {
            required property var modelData
            required property int index
            objectName: "ask-history-row-" + index
            width: list.width - 10; implicitHeight: 64
            Accessible.selected: selected
            selected: root.selectedID === modelData.id
            enabled: !root.reviewing && !service.historyBusy
            text: modelData.title
            Accessible.description: root.date(modelData.updated) + (modelData.archived ? ". Archived" : "")
            onClicked: root.selectedID = modelData.id
            onActiveFocusChanged: if (activeFocus) root.selectedID = modelData.id
            Keys.onDownPressed: Focus.row(list, index + 1)
            Keys.onUpPressed: Focus.row(list, index - 1)
            contentItem: ColumnLayout {
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: modelData.title; color: root.selectedID === modelData.id ? Theme.accent : Theme.text; Layout.fillWidth: true; font.weight: Font.Medium }
                    Label { text: root.date(modelData.updated); color: Theme.muted; font.pixelSize: Theme.supportSize }
                }
                Label {
                    text: (modelData.archived ? "Archived" : "Recent")
                        + (modelData.active ? " · Running" : "") + (!modelData.managed ? " · Custom policy; use OpenCode" : "")
                        + (service.retentionDays > 0 && modelData.updated > 0
                           && Date.now() - modelData.updated > service.retentionDays * 86400000 ? " · Older than retention" : "")
                    color: modelData.active ? Theme.accent : Theme.muted; font.pixelSize: Theme.supportSize; Layout.fillWidth: true
                }
            }
        }
        EmptyState {
            anchors.centerIn: parent; width: parent.width
            visible: list.count === 0
            title: service.historyBusy ? "Loading Ask history…" : !service.connected ? "Reconnect to read history"
                : root.query ? "No matching loaded conversations" : "No conversations in this view"
            detail: root.query ? "Change the search or load older conversations." : "Use the archive filter to switch views."
        }
    }
    RowLayout {
        visible: !root.reviewing
        Layout.fillWidth: true
        ActionButton {
            objectName: "ask-history-open"; text: "Open conversation"
            primary: true; disabledHint: root.unavailable
            enabled: root.idle && !!root.selected && root.selected.managed && !root.reviewing
            onClicked: root.resume()
        }
        ActionButton {
            objectName: "ask-history-archive"
            disabledHint: root.unavailable
            text: root.selected && root.selected.archived ? "Restore" : "Archive"
            enabled: root.idle && !!root.selected && root.selected.managed && !root.selected.active && !root.reviewing
            onClicked: service.historyAction("history-archive", { id: root.selected.id, archived: !root.selected.archived })
        }
        Item { Layout.fillWidth: true }
        ActionButton {
            objectName: "ask-history-review-delete"; text: "Review deletion…"; dangerous: true
            disabledHint: root.unavailable
            enabled: root.idle && !!root.selected && root.selected.managed && !root.selected.active && !root.reviewing
            onClicked: service.historyAction("history-plan", { id: root.selected.id })
        }
    }
    Rectangle { visible: !root.reviewing; Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
    RowLayout {
        visible: !root.reviewing
        Layout.fillWidth: true
        ActionButton {
            objectName: "ask-history-more"; text: "Load older"
            visible: !!history.more
            enabled: service.canWork && !service.historyBusy && !root.reviewing
            onClicked: service.historyAction("history-list", {})
        }
        HintText { text: service.retentionDays ? "Review after " + service.retentionDays + " days · Manual cleanup only" : "Keep forever · Change retention in Settings" }
        ActionButton {
            objectName: "ask-history-cleanup"
            visible: service.retentionDays > 0
            text: "Review old conversations…"
            hint: "Review up to 10 old, idle conversations from the loaded view."
            enabled: root.idle && service.retentionDays > 0 && !root.reviewing
            onClicked: service.historyAction("history-plan", {})
        }
    }
    Label {
        visible: !root.reviewing && !!history.limited
        text: "Showing up to 500 conversations. Use OpenCode for older history."
        color: Theme.muted; font.pixelSize: 11; Layout.fillWidth: true; wrapMode: Text.WordWrap; elide: Text.ElideNone
    }
    ColumnLayout {
        visible: root.reviewing
        Layout.fillWidth: true; spacing: 8
        Label { text: "Review permanent deletion"; color: Theme.dangerText; font.pixelSize: Theme.sectionSize; font.weight: Font.Medium }
        Label {
            text: "This removes the listed conversations from OpenCode, not just this panel. There is no undo. Active, changed, custom-policy or child-bearing sessions are refused."
            color: Theme.muted; Layout.fillWidth: true; wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
        Repeater {
            model: (service.historyPlan || {}).items || []
            Label {
                required property var modelData
                text: modelData.title + "\n" + modelData.id + " · " + root.date(modelData.updated)
                Layout.fillWidth: true; wrapMode: Text.WrapAnywhere; elide: Text.ElideNone; font.pixelSize: 12
            }
        }
        Repeater {
            model: (service.historyPlan || {}).skipped || []
            Label {
                required property var modelData
                text: "Kept " + modelData.id + ": " + modelData.reason
                color: Theme.muted; Layout.fillWidth: true; wrapMode: Text.WordWrap; elide: Text.ElideNone; font.pixelSize: 11
            }
        }
        Label {
            visible: !((service.historyPlan || {}).items || []).length
            text: "No eligible conversations in the loaded history."
            color: Theme.muted; Layout.fillWidth: true
        }
        RowLayout {
            ActionButton {
                objectName: "ask-history-confirm-delete"
                text: "Delete " + (((service.historyPlan || {}).items || []).length) + " permanently"
                dangerous: true
                enabled: root.idle && !!(service.historyPlan || {}).token
                onClicked: service.historyAction("history-delete", { token: service.historyPlan.token })
            }
            ActionButton {
                id: cancelReview
                objectName: "ask-history-cancel"
                text: "Cancel review"; enabled: !service.historyBusy
                onClicked: service.cancelHistoryPlan()
            }
        }
    }
}
