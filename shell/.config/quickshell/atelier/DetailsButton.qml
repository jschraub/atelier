import QtQuick

ActionButton {
    id: button
    required property string label
    property bool expanded: false
    accessibleToggle: true
    selected: expanded
    text: (expanded ? Icons.expand : Icons.forward) + "  " + label
    Accessible.name: label
    onClicked: expanded = !expanded
    showShortcut: !!hintShortcut
    Shortcut {
        sequence: button.hintShortcut
        enabled: button.visible && button.enabled && !!button.hintShortcut
        autoRepeat: false
        onActivated: {
            button.clicked();
            button.forceActiveFocus(Qt.ShortcutFocusReason);
        }
    }
}
