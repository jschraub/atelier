import QtQuick
import QtQuick.Layouts

RowLayout {
    id: root
    required property string title
    property string backLabel: ""
    property string refreshLabel: ""
    property string refreshName: ""
    property bool busy: false
    property alias refreshButton: refresh
    default property alias actions: trailing.data
    signal backRequested()
    signal refreshRequested()
    Layout.fillWidth: true
    spacing: 6

    data: [
        ActionButton {
            visible: !!root.backLabel
            text: Icons.back
            hint: root.backLabel
            Accessible.name: hint
            onClicked: root.backRequested()
        },
        Label {
            objectName: "panel-title"
            text: root.title
            font.pixelSize: Theme.titleSize
            font.weight: Font.DemiBold
            Layout.fillWidth: true
            Layout.minimumWidth: 0
        },
        ActionButton {
            id: refresh
            objectName: root.refreshName
            visible: !!root.refreshLabel
            enabled: !root.busy
            text: Icons.refresh
            hint: root.refreshLabel
            disabledHint: "Refreshing…"
            hintShortcut: "Alt+R"
            showShortcut: true
            Accessible.name: root.busy ? disabledHint : hint
            Shortcut {
                sequence: "Alt+R"
                enabled: refresh.visible && refresh.enabled
                autoRepeat: false
                onActivated: root.refreshRequested()
            }
            onClicked: root.refreshRequested()
            Rectangle {
                id: activity
                anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                visible: root.busy
                color: Theme.accent
                width: 24; height: 2; radius: 1
                SequentialAnimation on opacity {
                    running: root.busy && !Theme.reducedMotion
                    loops: Animation.Infinite
                    NumberAnimation { from: 1; to: 0.35; duration: 550 }
                    NumberAnimation { from: 0.35; to: 1; duration: 550 }
                    onStopped: activity.opacity = 1
                }
            }
        },
        RowLayout { id: trailing; visible: children.length > 0; spacing: 6 }
    ]
}
