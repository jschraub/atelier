import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell.Bluetooth
import "Focus.js" as Focus

AdaptivePanel {
    id: root
    required property var shell
    property var service: shell.desktopServices || null
    property var adapter: service && service.adapters.length ? service.adapters[0] : null
    property var ownedScan: null
    property var pendingDevice: null
    property bool pendingConnected: false
    readonly property var devices: adapter?.enabled ? adapter.devices.values : []
    readonly property int connectedCount: devices.filter(d => d.connected).length
    function deviceIcon(icon) {
        return ({ "audio-headset": "󰋎", "audio-headphones": "󰋋", "audio-card": "󰓃",
            "input-keyboard": "󰌌", "input-mouse": "󰍽", phone: "󰏲", computer: "󰌢" })[icon] || Icons.bluetooth;
    }
    function stopScan() {
        try { if (ownedScan) ownedScan.discovering = false; } catch (error) { /* Adapter was removed. */ }
        ownedScan = null;
        scanTimeout.stop();
    }
    Component.onDestruction: stopScan()
    onAdapterChanged: stopScan()
    Timer { id: scanTimeout; interval: 20000; onTriggered: root.stopScan() }
    Timer {
        id: connectionTimeout; interval: 15000
        onTriggered: {
            if (root.pendingDevice && root.pendingDevice.connected !== root.pendingConnected)
                shell.message = "Bluetooth change did not finish. Try again or use Advanced for details.";
            root.pendingDevice = null;
        }
    }
    Connections {
        target: root.pendingDevice
        function onConnectedChanged() {
            if (root.pendingDevice && root.pendingDevice.connected === root.pendingConnected) {
                shell.message = ""; root.pendingDevice = null; connectionTimeout.stop();
            }
        }
    }
    PanelHeader {
        title: "Bluetooth"
        backLabel: "Back to connectivity"
        onBackRequested: shell.open("network")
        ActionButton { text: !root.adapter ? "Unavailable" : root.adapter.enabled ? "On" : "Off"; Accessible.name: "Bluetooth"; accessibleToggle: true; selected: !!root.adapter && root.adapter.enabled; enabled: !!root.adapter; onClicked: root.adapter.enabled = !root.adapter.enabled }
        InfoButton {
            id: pairing
            panel: root
            Accessible.name: "About Bluetooth pairing"
            detail: "Connect paired devices here. Use Advanced to pair a new device and confirm its PIN in Blueman."
        }
    }
    HintText { visible: pairing.selected; text: pairing.detail }
    Flow {
        visible: !!root.service && root.service.adapters.length > 1
        Layout.fillWidth: true
        Repeater {
            model: root.service ? root.service.adapters : []
            ActionButton { required property var modelData; visible: root.service.adapters.length > 1; text: modelData.name; selected: root.adapter === modelData; onClicked: root.adapter = modelData }
        }
    }
    RowLayout {
        visible: !!root.adapter && root.adapter.enabled
        Layout.fillWidth: true
        HintText { text: root.adapter?.discovering ? "Scanning for nearby devices…" : root.adapter?.name || "" }
        Label { text: root.connectedCount + " connected"; color: root.connectedCount ? Theme.good : Theme.muted; font.pixelSize: Theme.secondarySize }
    }
    RowLayout {
        ActionButton {
            objectName: "bluetooth-scan"
            disabledHint: !root.adapter ? "No Bluetooth adapter available." : !root.adapter.enabled ? "Turn Bluetooth on to scan." : "A scan is already running."
            text: root.ownedScan ? "Stop scan" : root.adapter && root.adapter.discovering ? "Scanning…" : "Scan for devices"
            enabled: !!root.adapter && root.adapter.enabled && (!root.adapter.discovering || !!root.ownedScan)
            onClicked: {
                if (root.ownedScan) root.stopScan();
                else if (!root.adapter.discovering) { root.ownedScan = root.adapter; root.adapter.discovering = true; scanTimeout.restart(); }
            }
        }
        Item { Layout.fillWidth: true }
        ActionButton { text: "Advanced / Pair ↗"; onClicked: { shell.send("open", { target: "bluetooth" }); shell.close(); } }
    }
    ListView {
        id: list; Layout.fillWidth: true; Layout.fillHeight: true
        Layout.preferredHeight: count ? Math.min(334, count * 68 - spacing) : empty.implicitHeight + 24
        model: root.devices
        spacing: 6; clip: true
        Controls.ScrollBar.vertical: ScrollHandle {}
        delegate: RowLayout {
            required property var modelData
            required property int index
            Keys.onDownPressed: Focus.row(list, index + 1)
            Keys.onUpPressed: Focus.row(list, index - 1)
            width: list.width; height: 62; spacing: 8
            Label { text: root.deviceIcon(modelData.icon); color: modelData.connected ? Theme.good : Theme.muted; font.pixelSize: 21; Accessible.ignored: true }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 4
                Label { text: modelData.name || modelData.address; Layout.fillWidth: true }
                Label {
                    Layout.fillWidth: true; font.pixelSize: Theme.supportSize; color: modelData.connected ? Theme.good : Theme.muted
                    text: (modelData.blocked ? "Blocked" : !modelData.paired ? "Pair in Advanced" : BluetoothDeviceState.toString(modelData.state))
                        + (modelData.batteryAvailable ? "\u2003" + Math.round(modelData.battery * 100) + "% battery" : "")
                }
            }
            ActionButton {
                objectName: "bluetooth-device-" + modelData.address
                text: modelData.connected ? "Disconnect" : "Connect"
                hint: modelData.address
                disabledHint: modelData.blocked ? "Unblock this device in Advanced." : !modelData.paired
                    ? "Pair this device in Advanced first." : "Wait for the current connection change to finish."
                Accessible.name: (modelData.connected ? "Disconnect " : "Connect ") + (modelData.name || modelData.address)
                enabled: !!root.adapter && root.adapter.enabled && modelData.paired && !modelData.blocked
                    && !root.pendingDevice
                    && modelData.state !== BluetoothDeviceState.Connecting && modelData.state !== BluetoothDeviceState.Disconnecting
                onClicked: {
                    root.pendingConnected = !modelData.connected;
                    root.pendingDevice = modelData;
                    shell.message = root.pendingConnected ? "Connecting Bluetooth device…" : "Disconnecting Bluetooth device…";
                    connectionTimeout.restart();
                    modelData.connected = root.pendingConnected;
                }
            }
        }
        EmptyState {
            id: empty
            icon: Icons.bluetooth
            anchors.centerIn: parent; width: parent.width; visible: list.count === 0
            title: !root.service ? "Bluetooth service unavailable" : !root.adapter ? "No Bluetooth adapter" : !root.adapter.enabled ? "Bluetooth is off" : "No devices listed"
            detail: !root.service || !root.adapter ? "Open Desktop health to inspect available services."
                : !root.adapter.enabled ? "Turn Bluetooth on when ready." : "Select Scan to look for devices. Pairing stays in Advanced."
        }
    }
}
