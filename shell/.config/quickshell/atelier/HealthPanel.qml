import QtQuick
import QtQuick.Layouts
import "Focus.js" as Focus

AdaptivePanel {
    id: root
    required property var shell
    readonly property var service: shell.healthService
    readonly property var status: service.status
    readonly property var counts: status.counts || {}
    readonly property var destinations: ({ updates: "Desktop updates", displays: "Docking and displays",
        audio: "Sound", audioDevices: "Audio devices", sharing: "Screen sharing", ai: "AI Ask and Work" })
    readonly property var rows: (status.findings || []).filter(row => filter.currentIndex === 1
        || (filter.currentIndex <= 0 ? row.state !== "OK" : row.state === categories[filter.currentIndex - 2].code))
    readonly property var categories: [
        { code: "DRIFT", title: "Needs attention", tint: Theme.dangerText },
        { code: "UNKNOWN", title: "Unverified", tint: Theme.muted },
        { code: "OK", title: "Matching", tint: Theme.good }
    ]
    spacing: 12
    function focusInitial() { header.refreshButton.forceActiveFocus(Qt.TabFocusReason); }
    PanelHeader {
        id: header
        title: "Desktop health"
        refreshName: "health-refresh"
        refreshLabel: "Refresh health"
        busy: root.service.busy
        onRefreshRequested: root.service.refresh()
        StatusBadge { visible: service.busy || service.stale; statusCode: service.busy ? "BUSY" : "STALE" }
        InfoButton {
            id: scope
            panel: root
            Accessible.name: "About desktop health checks"
            detail: "Read-only snapshot of packages, configuration and session state. Refresh after changes. Running services cannot confirm hardware operation."
        }
    }
    HintText { visible: scope.selected; text: scope.detail }
    RowLayout {
        objectName: "health-summary"
        visible: !!status.checked_at
        Layout.fillWidth: true
        uniformCellSizes: true
        Repeater {
            model: root.categories
            ActionButton {
                id: metric
                required property var modelData
                required property int index
                objectName: "health-count-" + modelData.code
                Layout.fillWidth: true; Layout.fillHeight: true
                selected: filter.currentIndex === index + 2
                Accessible.selected: selected
                readonly property int total: root.counts[modelData.code] || 0
                text: modelData.title + ": " + total
                hint: "Filter checks: " + modelData.title
                onClicked: filter.currentIndex = selected ? 0 : index + 2
                contentItem: GridLayout {
                    columns: metric.width < 200 ? 1 : 2
                    columnSpacing: 10; rowSpacing: 2
                    Label {
                        text: metric.total
                        font.pixelSize: Theme.metricSize
                        color: service.stale || !metric.total ? Theme.muted : metric.modelData.tint
                    }
                    Label {
                        text: metric.modelData.title; Layout.fillWidth: true
                        color: metric.selected ? Theme.accent : Theme.text
                        wrapMode: Text.Wrap; elide: Text.ElideNone
                    }
                }
            }
        }
    }
    Label {
        text: status.checked_at ? "Checked " + Qt.formatDateTime(new Date(status.checked_at), "d MMM yyyy, HH:mm") + (status.machine ? " · " + status.machine : "")
            : service.busy ? "Checking the setup and session. This can take up to two minutes." : "Select Refresh to inspect."
        color: Theme.muted; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.Wrap; elide: Text.ElideNone
    }
    SelectField {
        id: filter; objectName: "health-filter"; Layout.fillWidth: true
        Accessible.name: "Health findings filter"; model: ["Needs attention and unverified", "All checks"].concat(root.categories.map(c => c.title))
    }
    PanelList {
        id: list; objectName: "health-findings"
        minimumHeight: 120; maximumHeight: 460
        model: root.rows; spacing: 12
        delegate: ColumnLayout {
            id: row
            required property var modelData
            required property int index
            Keys.onDownPressed: Focus.row(list, index + 1)
            Keys.onUpPressed: Focus.row(list, index - 1)
            width: list.width - 12; spacing: 5
            RowLayout {
                Layout.fillWidth: true
                Label { text: row.modelData.group; color: Theme.muted; font.pixelSize: Theme.supportSize; Layout.fillWidth: true }
                StatusBadge { statusCode: service.stale ? "STALE" : row.modelData.state }
            }
            RowLayout {
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    Label { text: row.modelData.label; font.weight: Font.Medium; Layout.fillWidth: true; wrapMode: Text.Wrap; elide: Text.ElideNone }
                    HintText { text: row.modelData.detail }
                }
                ActionButton {
                    objectName: "health-open-" + row.index
                    visible: !!root.destinations[row.modelData.panel]
                    text: root.destinations[row.modelData.panel] ? root.destinations[row.modelData.panel] + "  " + Icons.forward : ""
                    Accessible.name: "Open " + root.destinations[row.modelData.panel] + " for " + row.modelData.label
                    hint: "Opens the panel only. Repairs and changes need their own explicit approval."
                    onClicked: shell.open(row.modelData.panel, shell.menuScreen)
                }
            }
            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.line }
        }
        EmptyState {
            anchors.centerIn: parent; width: parent.width; visible: list.count === 0
            title: service.busy ? "Checking desktop health…" : !service.available ? "Health results unavailable" : "No findings in this view"
            detail: service.busy ? "Previous results stay marked as a snapshot." : !service.available
                ? "Refresh to reconnect. No repair has been attempted." : "Use All checks to inspect matching checks."
        }
    }
    Label {
        visible: !!service.message; text: service.message
        color: service.available ? Theme.muted : Theme.dangerText
        Accessible.role: Accessible.AlertMessage
        Layout.fillWidth: true; wrapMode: Text.Wrap; elide: Text.ElideNone
    }
    RowLayout {
        Layout.fillWidth: true
        Item { Layout.fillWidth: true }
        ActionButton { objectName: "health-updates"; text: "Setup and updates"; onClicked: shell.open("updates", shell.menuScreen) }
    }
}
