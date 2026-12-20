import QtQuick
import QtQuick.Controls as Controls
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
    ListView {
        id: list
        Layout.preferredHeight: count ? Math.min(420, Math.max(contentHeight, 80)) : empty.implicitHeight + 24
        Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 8
        model: root.service ? root.service.history : []
        Controls.ScrollBar.vertical: ScrollHandle {}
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
