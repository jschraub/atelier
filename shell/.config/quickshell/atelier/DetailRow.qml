import QtQuick
import QtQuick.Layouts

Item {
    id: root
    required property string label
    required property string value
    Layout.fillWidth: true
    implicitHeight: Math.max(keyText.implicitHeight, valueText.implicitHeight)
    Label {
        id: keyText
        width: root.width * 0.48
        text: root.label
        font.pixelSize: Theme.secondarySize
        color: Theme.muted
        wrapMode: Text.Wrap
        elide: Text.ElideNone
    }
    TextEdit {
        id: valueText
        x: keyText.width + 12
        width: Math.max(0, root.width - x)
        readOnly: true
        selectByMouse: true
        text: root.value
        textFormat: TextEdit.PlainText
        wrapMode: TextEdit.Wrap
        horizontalAlignment: TextEdit.AlignRight
        font.family: Theme.mono
        font.pixelSize: Theme.secondarySize
        color: Theme.text
        selectionColor: Theme.accent
        selectedTextColor: Theme.background
        Accessible.name: root.label + ": " + root.value
    }
}
