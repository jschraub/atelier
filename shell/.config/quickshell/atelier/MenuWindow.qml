import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "Focus.js" as Focus
import "PanelRegistry.js" as Registry

PanelWindow {
    id: window
    required property var shell
    screen: shell.menuScreen
    visible: shell.panel !== "" && !shell.testing && shell.menuScreen !== null
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "atelier-menu"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    color: "transparent"
    readonly property var panel: Registry.lookup(shell.panel)
    readonly property bool centered: !!panel?.centered
    readonly property var pages: ({
        launcher, ai, updates, health, battery, displays, bindings, audio, audioDevices,
        bluetooth, media, tray, network, calendar, power, notifications: notificationCenter,
        clipboard, sharing
    })
    readonly property rect cardGeometry: Qt.rect(card.x, card.y, card.width, card.height)
    function focusNext(forward) { Focus.cycle(card, window.contentItem.Window.activeFocusItem, forward); }
    Connections {
        target: window.contentItem.Window.window
        function onActiveFocusItemChanged() {
            const item = window.contentItem.Window.activeFocusItem;
            if (item && window.visible) Qt.callLater(() => Focus.reveal(item));
        }
    }
    Rectangle { anchors.fill: parent; color: window.centered ? "#55000000" : "#10000000" }
    MouseArea { anchors.fill: parent; onClicked: shell.close() }
    Rectangle {
        id: card
        objectName: "menu-card"
        Accessible.role: Accessible.Pane
        Accessible.name: window.panel?.title || "Atelier"
        width: Math.min(window.panel?.width ?? 0, window.width - 32)
        readonly property real feedbackHeight: feedback.visible ? feedback.implicitHeight + 12 : 0
        height: Math.min(feedbackHeight + (contents.item?.panelHeight ?? 0),
                         window.height - Theme.barHeight - 40)
        x: window.centered ? (window.width - width) / 2 : window.width - width - 12
        y: window.centered ? Math.max(Theme.barHeight + 16, (window.height - height) * 0.32) : Theme.barHeight + 12
        color: Theme.panel
        radius: Theme.radius
        border.color: Theme.line
        // Consume the card background, without turning headers into menu entries.
        MouseArea { anchors.fill: parent; onClicked: mouse => mouse.accepted = true }
        Label {
            id: feedback
            objectName: "menu-feedback"
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 20 }
            text: shell.message || contents.item?.progress || ""
            visible: !!text
            color: shell.message ? Theme.dangerText : Theme.accent
            wrapMode: Text.Wrap
            maximumLineCount: 3
            Accessible.name: text
        }
        Flickable {
            // Keep controls reachable when output/Qt scaling leaves a small
            // logical viewport; inner lists retain their own scrolling.
            id: viewport
            objectName: "menu-viewport"
            anchors { fill: parent; margins: 20; bottomMargin: 20 + card.feedbackHeight }
            contentWidth: width
            contentHeight: Math.max(height, body.implicitHeight)
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            Controls.ScrollBar.vertical: ScrollHandle {}
            ColumnLayout {
                id: body
                width: viewport.width
                height: viewport.contentHeight
                spacing: 12
                Loader {
                    id: contents
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: item ? item.implicitHeight : 0
                    onLoaded: Qt.callLater(function() {
                        if (contents.item && typeof contents.item.focusInitial === "function") contents.item.focusInitial();
                        else Focus.first(contents.item);
                    })
                    sourceComponent: window.panel ? window.pages[window.panel.id] : null
                }
            }
        }
    }
    Shortcut {
        sequence: "Escape"; enabled: window.visible && !Focus.popupOpen(contents.item); autoRepeat: false
        onActivated: {
            if (contents.item && typeof contents.item.dismiss === "function" && contents.item.dismiss()) return;
            shell.close();
        }
    }
    Shortcut { sequence: "Tab"; enabled: window.visible && !Focus.popupOpen(contents.item); onActivated: window.focusNext(true) }
    Shortcut { sequence: "Shift+Tab"; enabled: window.visible && !Focus.popupOpen(contents.item); onActivated: window.focusNext(false) }
    Component { id: launcher; Launcher { shell: window.shell } }
    Component { id: ai; AIPanel { shell: window.shell } }
    Component { id: updates; UpdatePanel { shell: window.shell } }
    Component { id: health; HealthPanel { shell: window.shell } }
    Component { id: battery; BatteryPanel { shell: window.shell } }
    Component { id: displays; DisplayPanel { shell: window.shell } }
    Component { id: bindings; Bindings { shell: window.shell } }
    Component { id: audio; AudioPanel { shell: window.shell } }
    Component { id: audioDevices; AudioDevicesPanel { shell: window.shell } }
    Component { id: bluetooth; BluetoothPanel { shell: window.shell } }
    Component { id: media; MediaPanel { shell: window.shell } }
    Component { id: tray; TrayPanel { shell: window.shell } }
    Component { id: network; NetworkPanel { shell: window.shell } }
    Component { id: calendar; CalendarPanel {} }
    Component { id: power; PowerPanel { shell: window.shell } }
    Component { id: notificationCenter; NotificationCenter { service: window.shell.notificationService } }
    Component { id: clipboard; ClipboardPanel { shell: window.shell } }
    Component { id: sharing; SharingPanel { shell: window.shell } }
}
