import QtQuick
import QtQuick.Layouts
import "Focus.js" as Focus

AdaptivePanel {
    id: root
    required property var service
    function focusInitial() { dndButton.forceActiveFocus(Qt.TabFocusReason); }
    spacing: 12
    PanelHeader {
        title: "Notifications"
        Label { visible: list.count > 0; text: list.count; color: Theme.muted; font.features: ({ "tnum": 1 }) }
        ActionButton { text: "Clear"; enabled: !!root.service && root.service.history.length > 0; disabledHint: "No notifications to clear."; onClicked: root.service.clear() }
    }
    ActionButton {
        id: dndButton
        objectName: "notifications-dnd"
        text: selected ? "󰂛  Do not disturb    On" : "󰂚  Do not disturb    Off"
        Accessible.name: "Do not disturb"; accessibleToggle: true
        selected: !!root.service && root.service.dnd; enabled: !!root.service
        hint: "Silence popups except critical alerts. History stays available."
        onClicked: root.service.dnd = !root.service.dnd
    }
    HintText { visible: dndButton.selected; text: "Only critical alerts will pop up." }
    PanelList {
        id: list
        minimumHeight: 80; maximumHeight: 420; emptyHeight: empty.implicitHeight + 24
        spacing: 8
        model: root.service ? root.service.history : []
        delegate: NotificationCard {
            required property var modelData
            required property int index
            width: list.width - (list.contentHeight > list.height ? 10 : 0); record: modelData; service: root.service
            Keys.onDownPressed: Focus.row(list, index + 1)
            Keys.onUpPressed: Focus.row(list, index - 1)
        }
        EmptyState {
            id: empty
            icon: Icons.notifications
            anchors.centerIn: parent; width: parent.width; visible: list.count === 0
            title: root.service ? "No notifications" : "Notifications unavailable"
            detail: root.service ? "New notifications will appear here." : "Notification handling is disabled in this preview."
        }
    }
}
