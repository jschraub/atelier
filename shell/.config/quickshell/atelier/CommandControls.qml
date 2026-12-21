import QtQuick
import Quickshell.Bluetooth
import "Commands.js" as Commands

// A controller over existing Atelier services, not another daemon or discovery
// loop. Rows are read-only; only run() mutates state after explicit activation.
QtObject {
    id: root
    required property var shell
    property int sequence: 0
    property var pending: null
    readonly property bool busy: !!pending
    readonly property bool networkBusy: !!pending?.network
    readonly property bool ownsLauncher: shell.panel === "launcher" && shell.launcherRequest === pending?.launcherRequest
    readonly property var rows: Commands.controls(shell).map(row => {
        const description = Commands.controlBlocker(row, shell);
        return description ? Object.assign({}, row, { disabled: true, description }) : row;
    })
    function reset() {
        pending = null;
    }
    function fail(message) {
        if (ownsLauncher) shell.message = message;
        reset();
    }
    function finish() {
        const closeLauncher = ownsLauncher;
        reset();
        if (closeLauncher) shell.close();
    }
    function backendResult(data) {
        if (data.action !== "command-control" || !pending?.requestId || data.requestId !== pending.requestId) return;
        if (data.ok) finish();
        else fail(data.message || "Control failed. Open its panel for details.");
    }
    function checkPending() {
        if (pending?.target && pending.target[pending.field] === pending.value) finish();
    }
    function applyBluetooth() {
        pending.target[pending.field] = pending.value;
        checkPending();
    }
    readonly property Timer timeout: Timer {
        interval: 15000
        running: !!root.pending?.field
        onTriggered: {
            root.checkPending();
            if (root.busy) root.fail("Control did not finish. Open its panel to check the current state. No action was retried.");
        }
    }
    readonly property Connections observer: Connections {
        target: root.pending?.target || null
        ignoreUnknownSignals: true
        function onConnectedChanged() { root.checkPending(); }
        function onEnabledChanged() { root.checkPending(); }
    }
    function run(row) {
        if (!row || row.kind !== "control" || row.disabled || busy) return;
        const blocker = Commands.controlBlocker(row, shell);
        shell.message = blocker ? blocker + ". No action was queued." : "";
        if (blocker) return;
        pending = Commands.operation(row, shell.launcherRequest, row.native ? 0 : ++sequence);
        const service = shell.desktopServices;
        try {
            if (!row.native) {
                if (!shell.send("command-control", { id: row.id, value: row.value,
                    uuid: row.uuid, requestId: pending.requestId })) reset();
            } else if (row.native === "quiet") {
                if (!shell.notificationService) { fail("Notification service unavailable."); return; }
                shell.notificationService.dnd = row.value;
                finish();
            } else if (row.native === "bluetooth-power") {
                if (!service || !service.adapters.includes(row.target)) { fail("Bluetooth adapter is no longer available."); return; }
                applyBluetooth();
            } else if (row.native === "bluetooth-device") {
                if (!service || !service.adapters.includes(row.adapter) || !row.adapter.enabled
                        || !row.adapter.devices.values.includes(row.target) || !row.target.paired || row.target.blocked
                        || [BluetoothDeviceState.Connecting, BluetoothDeviceState.Disconnecting].includes(row.target.state)) {
                    fail("Bluetooth device is unavailable or busy. Open Bluetooth for details."); return;
                }
                applyBluetooth();
            } else if (row.native === "audio-device") {
                if (!service || !(row.input ? service.inputs : service.outputs).includes(row.target)) {
                    fail("Audio device is no longer available."); return;
                }
                service.setDefault(row.target, row.input);
                finish();
            } else if (row.native.startsWith("media-")) {
                const player = row.target;
                if (!service || !service.players.includes(player) || !player.canControl) {
                    fail("Media player is no longer available."); return;
                }
                if (row.native === "media-toggle" && player.canTogglePlaying) player.togglePlaying();
                else if (row.native === "media-next" && player.canGoNext) player.next();
                else if (row.native === "media-previous" && player.canGoPrevious) player.previous();
                else { fail("The player does not support this action."); return; }
                finish();
            } else fail("Control is no longer available.");
        } catch (error) {
            fail("Control failed. Open its panel for details. No action was retried.");
        }
    }
}
