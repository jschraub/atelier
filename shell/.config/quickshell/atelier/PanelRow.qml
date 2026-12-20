import QtQuick
import QtQuick.Controls as Controls
import "Focus.js" as Focus

Controls.AbstractButton {
    id: row
    required property int index
    required property var modelData
    readonly property var view: ListView.view
    property bool selected: index === view.currentIndex
    property bool highlighted: selected
    width: view.width - 8
    height: view.rowHeight
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.selected: selected
    function focusRow(target) { Focus.row(view, target); }
    Keys.onDownPressed: focusRow(index + 1)
    Keys.onUpPressed: focusRow(index - 1)
    Keys.onReturnPressed: event => { if (!event.isAutoRepeat && enabled) clicked(); }
    Keys.onEnterPressed: event => { if (!event.isAutoRepeat && enabled) clicked(); }
    background: Rectangle {
        radius: 8
        color: row.highlighted ? Theme.raised : "transparent"
        border.width: row.visualFocus ? 1 : 0
        border.color: Theme.accent
    }
}
