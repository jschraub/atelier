import QtQuick
import QtQuick.Layouts
import QtTest
import Quickshell
import Quickshell.Io
import "." as Atelier
import "Focus.js" as Focus

ShellRoot {
    property int selections: 0
    property int activations: 0
    property bool closed: false
    QtObject {
        id: fake
        property var desktopServices: ({ players: [], adapters: [], trayItems: [] })
        property var state: ({ microphone: null })
        property string destination: ""
        function open(name) { destination = name; }
    }
    FloatingWindow {
        implicitWidth: 420
        implicitHeight: page.item ? page.item.panelHeight : 200
        Loader {
            id: page
            anchors { fill: parent; margins: 20 }
        }
    }
    Component { id: tray; Atelier.TrayPanel { shell: fake } }
    Component { id: media; Atelier.MediaPanel { shell: fake } }
    Component { id: bluetooth; Atelier.BluetoothPanel { shell: fake } }
    Component { id: audio; Atelier.AudioDevicesPanel { shell: fake } }
    FloatingWindow {
        id: window
        implicitWidth: 500; implicitHeight: 550
        color: Atelier.Theme.panel
        ColumnLayout {
            id: form
            anchors { fill: parent; margins: 20 }
            spacing: 12
            Atelier.SearchField { objectName: "search"; Layout.fillWidth: true; placeholderText: "Search fixture" }
            Atelier.SelectField {
                id: selector; objectName: "select"; Layout.fillWidth: true
                Accessible.name: "Fixture options"; model: ["First option", "Second option", "Third option"]
                onActivated: selections++
            }
            Atelier.TextEditor { objectName: "editor"; Layout.fillWidth: true; Layout.preferredHeight: 100; Accessible.name: "Fixture editor" }
            Atelier.ActionButton { objectName: "action"; text: "Explicit action"; onClicked: activations++ }
            Atelier.ActionButton {
                id: disabled
                enabled: false; dangerous: true; text: "Stop"
                disabledHint: "No session running."
                onClicked: activations++
            }
            Atelier.ActionButton { id: selectedButton; enabled: false; selected: true; text: "Balanced" }
            Atelier.EmptyState { id: empty; objectName: "empty"; Layout.fillWidth: true; title: "No devices listed"; detail: "Choose Scan to discover devices. Nothing connects automatically." }
            Item { Layout.fillHeight: true }
        }
        TestCase { id: keyboard; when: false }
        Shortcut { sequence: "Tab"; enabled: !Focus.popupOpen(form); onActivated: Focus.cycle(form, window.contentItem.Window.activeFocusItem, true) }
        Shortcut { sequence: "Shift+Tab"; enabled: !Focus.popupOpen(form); onActivated: Focus.cycle(form, window.contentItem.Window.activeFocusItem, false) }
        Shortcut { sequence: "Escape"; enabled: !Focus.popupOpen(form); onActivated: closed = true }
    }
    function find(item, name) {
        if (item.objectName === name) return item;
        for (const child of item.children || []) { const result = find(child, name); if (result) return result; }
        return null;
    }
    IpcHandler {
        target: "test"
        function loadPanel(name: string, count: int): void {
            page.sourceComponent = null;
            const items = Array.from({length: count}, (_, i) => ({ id: String(i), title: "App " + i,
                icon: "", tooltipTitle: "App", hasMenu: false }));
            fake.desktopServices = { players: [], adapters: [], trayItems: items, inputs: [], outputs: [],
                defaultInput: null, defaultOutput: null };
            if (name === "media" && count) {
                fake.desktopServices.players = [{ identity: "Music", trackTitle: "Track", trackArtist: "Artist",
                    lengthSupported: true, positionSupported: true, length: 229, position: 77, isPlaying: true,
                    canControl: false, canRaise: false }];
            }
            if (name === "audio" && count) {
                fake.desktopServices.outputs = [{ id: 1, description: "Speakers" }];
                fake.desktopServices.defaultOutput = { id: 1 };
            }
            if (name === "bluetooth" && count) {
                fake.desktopServices.adapters = [{ enabled: true, discovering: false, name: "Adapter", devices: { values: [
                    { address: "fixture", name: "Headphones", icon: "audio-headphones", paired: false, connected: false }
                ] } }];
            }
            page.sourceComponent = ({tray, media, bluetooth, audio})[name];
        }
        function hoverDisabled(): void { keyboard.mouseMove(disabled, 10, 10); }
        function clickDisabled(): void { keyboard.mouseClick(disabled, 10, 10); }
        function focusControl(name: string, keyboard: bool): void {
            window.contentItem.Window.window.requestActivate();
            const item = find(form, name);
            if (item) Qt.callLater(() => item.forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.MouseFocusReason));
        }
        function key(sequence: string): void {
            window.contentItem.Window.window.requestActivate(); keyboard.keySequence(sequence);
        }
        function status(): string {
            const active = window.contentItem.Window.activeFocusItem;
            const controls = ["search", "select", "editor", "action"].map(name => {
                const item = find(form, name);
                return { name: name, color: String(item.background.border.color), border: item.background.border.width,
                    focus: item.activeFocus, reason: item.focusReason, visual: item.visualFocus, accessible: item.Accessible.name };
            });
            const tip = disabled.data.find(o => o.objectName === "atelier-tooltip");
            return JSON.stringify({ controls: controls, popup: Focus.popupOpen(form), closed: closed,
                panelHeight: page.item ? page.item.panelHeight : 0,
                elapsed: page.item && find(page.item, "media-elapsed")?.text,
                defaultSelected: page.item && find(page.item, "audio-device-1")?.selected,
                connectEnabled: page.item && find(page.item, "bluetooth-device-fixture")?.enabled,
                disabledTip: !!tip && tip.visible, disabledDescription: disabled.Accessible.description,
                disabledColor: String(find(disabled, "button-label").color),
                selectedColor: String(find(selectedButton, "button-label").color), muted: String(Atelier.Theme.muted),
                index: selector.currentIndex, selections: selections, activations: activations,
                focused: active ? active.objectName : "", emptyName: empty.Accessible.name,
                accent: String(Atelier.Theme.accent), line: String(Atelier.Theme.line) });
        }
    }
}
