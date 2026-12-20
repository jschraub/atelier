import QtQuick

ActionButton {
    required property Item panel
    required property string detail
    property bool dismissed: false
    text: Icons.info
    textColor: Theme.muted
    selected: panel.pinned === this
    accessibleToggle: true
    hint: selected || dismissed ? "" : detail
    onSelectedChanged: if (!selected) dismissed = true
    onHoveredChanged: if (hovered) dismissed = false
    onVisualFocusChanged: if (visualFocus) dismissed = false
    Accessible.description: detail
    onClicked: panel.pinned = selected ? null : this
}
