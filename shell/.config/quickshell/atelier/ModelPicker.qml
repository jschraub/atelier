import QtQuick
import QtQuick.Layouts
import "AIState.js" as AI

SelectField {
    id: root
    required property var models
    required property var choice
    required property string defaultLabel
    signal chosen(var selection)
    // Resolve against the installed ComboBox model. Replacing it resets Qt's
    // currentIndex, even when the previous selection was explicitly missing.
    readonly property int choiceIndex: choice ? AI.modelIndex(model, choice) : 0
    readonly property bool available: choiceIndex >= 0
    Layout.fillWidth: true
    model: [{ label: defaultLabel, id: "", providerID: "" }].concat(models)
    textRole: "label"
    currentIndex: choiceIndex
    displayText: available ? currentText : "Choose an available model"
    onActivated: index => root.chosen(index > 0 ? models[index - 1] : null)
}
