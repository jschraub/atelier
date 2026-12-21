import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: root
    required property var service
    property var selectedModel: null
    spacing: 8
    SelectField {
        Layout.fillWidth: true; model: service.projects; textRole: "name"
        currentIndex: -1; displayText: currentIndex < 0 ? "Choose a known project" : currentText
        Accessible.name: "Work project"
        onActivated: index => directory.text = service.projects[index].directory
    }
    SearchField {
        id: directory
        objectName: "ai-work-directory"
        Layout.fillWidth: true; placeholderText: "Or enter an absolute project directory"
        Accessible.name: "New work directory"
    }
    ModelPicker {
        id: picker
        objectName: "ai-work-model"
        models: service.models
        choice: root.selectedModel
        defaultLabel: "OpenCode's project default"
        Accessible.name: "New work model"
        onChosen: selection => root.selectedModel = selection
    }
    ActionButton {
        objectName: "ai-work-create"
        text: service.workBusy ? "Creating…" : "Create session"
        enabled: service.canWork && directory.text.trim().length > 0 && !service.workBusy && picker.available
        disabledHint: !picker.available ? "Choose an available model or the project default." : ""
        onClicked: service.work("create", { directory: directory.text, model: root.selectedModel })
    }
    HintText {
        text: "Creation does not run a prompt. Project instructions and OpenCode permissions apply when work begins."
        font.pixelSize: 11
    }
}
