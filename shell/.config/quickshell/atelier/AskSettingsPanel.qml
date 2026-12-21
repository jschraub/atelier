import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: root
    required property var service
    readonly property var retention: [
        { label: "Ask history: keep forever", days: 0 },
        { label: "Review conversations older than 7 days", days: 7 },
        { label: "Review conversations older than 30 days", days: 30 },
        { label: "Review conversations older than 90 days", days: 90 }
    ]
    spacing: 12
    Label { text: "Ask defaults"; font.pixelSize: Theme.sectionSize; font.weight: Font.Medium }
    ActionButton {
        objectName: "ai-allow-web"
        text: "Web search and fetch: " + (selected ? "On" : "Off")
        Accessible.name: "Allow web search and fetch for Ask"
        accessibleToggle: true; selected: service.settingsAllowWeb
        enabled: !service.askBusy
        onClicked: service.settingsAllowWeb = !service.settingsAllowWeb
    }
    SelectField {
        objectName: "ai-retention"
        Layout.fillWidth: true
        model: root.retention; textRole: "label"
        currentIndex: root.retention.findIndex(option => option.days === service.settingsRetentionDays)
        Accessible.name: "Ask history retention period"
        onActivated: index => service.settingsRetentionDays = model[index].days
    }
    RowLayout {
        Layout.fillWidth: true
        HintText { text: "Saved defaults apply to future questions. Retention marks conversations for review in History. Nothing is deleted automatically." }
        ActionButton {
            objectName: "ai-save-defaults"
            primary: true
            disabledHint: service.askBusy ? "Wait for the current answer to finish." : "Connect to OpenCode first."
            text: "Save Ask defaults"; enabled: service.canWork && !service.askBusy
            onClicked: service.send("preferences", { model: service.selectedModel, allowWeb: service.settingsAllowWeb,
                retentionDays: service.settingsRetentionDays })
        }
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
    Label { text: "Providers"; font.pixelSize: Theme.sectionSize; font.weight: Font.Medium }
    HintText { text: "OpenCode manages sign-in and credentials. Subscription sign-in and API billing are separate choices." }
    Repeater {
        model: service.providers
        DetailRow { required property var modelData; label: modelData.name || modelData.id; value: modelData.activation || "Unknown" }
    }
    Flow {
        Layout.fillWidth: true; spacing: 6
        ActionButton { text: "Connect providers ↗"; enabled: service.started; onClicked: service.send("connect") }
        ActionButton { text: "Provider configuration ↗"; enabled: service.started; onClicked: service.send("edit-config") }
        ActionButton { text: "Provider guide ↗"; enabled: service.started; onClicked: service.send("provider-config") }
    }
}
