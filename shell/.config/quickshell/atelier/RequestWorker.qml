import QtQuick
import Quickshell.Io

// One request at a time. Only status reads can start a helper.
QtObject {
    id: root
    required property string helper
    property bool opened: false
    property int pollInterval: 0
    property int statusTimeout: 20000
    property int actionTimeout: 60000
    property string timeoutHint: ""
    readonly property bool started: process.ready
    readonly property bool busy: process.pending !== 0
    signal requesting()
    signal received(var data)
    signal rejected(string reason)
    signal invalid()
    signal diagnostic()
    signal stopped(string reason)

    onOpenedChanged: if (opened && process) refresh()
    function refresh() {
        if (process.stopping) process.refreshRequested = true;
        else if (!process.running) process.running = true;
        else request("status");
    }
    function request(action, fields) {
        if (!started || !process.running || busy || (!opened && action !== "status")) return false;
        const requestId = ++process.sequence;
        const request = Object.assign({}, fields, { action, requestId });
        process.pending = requestId;
        deadline.reading = action === "status";
        deadline.restart();
        requesting();
        process.write(JSON.stringify(request) + "\n");
        return true;
    }
    function receive(line) {
        if (!busy) return;
        let reply;
        try { reply = JSON.parse(line); } catch (error) { reply = null; }
        const result = reply?.type === "result" && Number.isInteger(reply.requestId);
        if (result && reply.requestId !== process.pending) return;
        deadline.stop();
        process.pending = 0;
        if (reply?.type === "unavailable" && typeof reply.message === "string") {
            process.unavailable = reply.message;
            stopped(reply.message);
        } else if (!result || typeof reply.ok !== "boolean") {
            invalid();
        } else if (reply.ok) {
            received(reply.data);
        } else if (typeof reply.message === "string") {
            rejected(reply.message);
        } else invalid();
    }
    // A hidden panel still owns its in-flight operation. Polling and late
    // replies must never extend its deadline or replay it after a restart.
    readonly property Timer deadline: Timer {
        property bool reading: true
        interval: reading ? root.statusTimeout : root.actionTimeout
        onTriggered: {
            if (!root.busy) return;
            process.stopping = true;
            process.ready = false;
            process.pending = 0;
            const message = reading
                ? "Status timed out. Previous results are stale. Refresh to reconnect."
                : "Request timed out. The outcome is unknown. Refresh to inspect current state. No action was retried.";
            root.stopped(message + (root.timeoutHint ? " " + root.timeoutHint : ""));
            // Signal the helper alone. A separately launched terminal can
            // still be active. Give the update bridge time to reap its provider.
            process.signal(15);
        }
    }
    readonly property Timer shutdown: Timer {
        interval: 7000
        running: process.stopping
        onTriggered: if (process.stopping && process.running) process.signal(9)
    }
    readonly property Process process: Process {
        property bool ready: false
        property bool stopping: false
        property bool refreshRequested: false
        property int sequence: 0
        property int pending: 0
        property string unavailable: ""
        command: ["python3", "-B", Qt.resolvedUrl(root.helper).toString().replace("file://", "")]
        stdinEnabled: true
        onStarted: {
            unavailable = "";
            ready = true;
            root.request("status");
        }
        stdout: SplitParser { onRead: line => root.receive(line) }
        stderr: SplitParser { onRead: if (!process.stopping) root.diagnostic() }
        onExited: {
            root.deadline.stop();
            ready = false;
            pending = 0;
            if (stopping) {
                stopping = false;
                if (refreshRequested && root.opened) root.refresh();
                refreshRequested = false;
            } else if (!unavailable) root.stopped("");
        }
    }
    readonly property Timer poll: Timer {
        interval: Math.max(1, root.pollInterval)
        repeat: true
        running: root.opened && root.started && root.pollInterval > 0
        onTriggered: root.request("status")
    }
}
