import QtQuick
import Quickshell.Io

// One request at a time. Only status reads can start a helper.
QtObject {
    id: root
    required property string helper
    property bool opened: false
    property int pollInterval: 0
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
        if (!process.running) process.running = true;
        else request("status");
    }
    function request(action, fields) {
        if (!started || !process.running || busy || (!opened && action !== "status")) return false;
        const requestId = ++process.sequence;
        const request = Object.assign({}, fields, { action, requestId });
        process.pending = requestId;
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
    readonly property Process process: Process {
        property bool ready: false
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
        stderr: SplitParser { onRead: root.diagnostic() }
        onExited: {
            ready = false;
            pending = 0;
            if (!unavailable) root.stopped("");
        }
    }
    readonly property Timer poll: Timer {
        interval: Math.max(1, root.pollInterval)
        repeat: true
        running: root.opened && root.started && root.pollInterval > 0
        onTriggered: root.request("status")
    }
}
