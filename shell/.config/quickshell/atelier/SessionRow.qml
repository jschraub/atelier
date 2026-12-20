import QtQuick
import QtQuick.Layouts
import "Focus.js" as Focus

ActionButton {
    id: row
    required property int index
    required property var modelData
    required property string status
    required property string detail
    property color statusColor: Theme.muted
    property color detailColor: Theme.muted
    property bool directory: false
    width: ListView.view.width - 10
    implicitHeight: ListView.view.rowHeight
    text: modelData.title
    Accessible.selected: selected
    Keys.onDownPressed: Focus.row(ListView.view, index + 1)
    Keys.onUpPressed: Focus.row(ListView.view, index - 1)
    contentItem: ColumnLayout {
        RowLayout {
            Layout.fillWidth: true
            Label {
                text: row.text
                Layout.fillWidth: true
                color: row.selected ? Theme.accent : Theme.text
                font.weight: Font.Medium
            }
            Label { text: row.status; color: row.statusColor; font.pixelSize: Theme.supportSize }
        }
        Label {
            text: row.detail
            Layout.fillWidth: true
            color: row.detailColor
            elide: row.directory ? Text.ElideMiddle : Text.ElideRight
            font.family: row.directory ? Theme.mono : Theme.font
            font.pixelSize: Theme.supportSize
        }
    }
}
