import QtQuick
import Quickshell.Io

QtObject {
    id: root
    // A QML reload discards RAM history; the runtime pause flag is preserved.
    property bool opened: false
    property bool ready: false
    property bool paused: false
    property int generation: 0
    property int sequence: 0
    property int pendingCopy: 0
    readonly property bool busy: pendingCopy !== 0
    property bool searching: false
    property int count: 0
    property int expirySeconds: 0
    property var items: []
    property string query: ""
    property string message: ""
    property bool started: false
    signal copied()
    function send(action, extra) {
        if (started) worker.write(JSON.stringify(Object.assign({}, extra, { action, generation })) + "\n");
    }
    function invalidate() {
        generation++;
        items = [];
        pendingCopy = 0;
        searching = opened && started;
        debounce.stop();
    }
    function search(value) {
        if (!opened || value === query) return;
        invalidate();
        query = value;
        if (started) debounce.restart();
    }
    function canUse(id) {
        return started && opened && !searching && !busy && !!id && items.some(item => item.id === id);
    }
    function copy(id) {
        if (!canUse(id)) return;
        pendingCopy = ++sequence;
        send("copy", { id, requestId: pendingCopy });
    }
    function remove(id) { if (canUse(id)) send("delete", { id }); }
    function clear() { if (started && !busy) send("clear"); }
    function togglePaused() { if (started) send("pause", { paused: !paused }); }
    function setExpiry(seconds) { if (started && !busy) send("expiry", { seconds: seconds }); }
    function receive(line) {
        try {
            const event = JSON.parse(line), data = event.data;
            if (data.generation !== generation) return;
            if (event.type === "copied" || data.requestId !== undefined) {
                if (!pendingCopy || data.requestId !== pendingCopy) return;
                pendingCopy = 0;
            }
            ready = !!data.ready; paused = !!data.paused; count = data.count || 0;
            expirySeconds = data.expirySeconds || 0;
            items = opened ? data.items || [] : [];
            searching = false;
            message = data.message || "";
            if (event.type === "copied") copied();
        } catch (error) {
            invalidate();
            searching = false;
            message = "Clipboard connection returned invalid data. Reopen history to refresh.";
        }
    }
    onOpenedChanged: {
        invalidate();
        query = "";
        send(opened ? "list" : "hide", opened ? { query: "" } : {});
    }
    readonly property Timer debounce: Timer {
        interval: 80
        onTriggered: if (root.opened) root.send("list", { query: root.query })
    }
    property Process worker: Process {
        command: ["python3", "-B", Qt.resolvedUrl("clipboard.py").toString().replace("file://", ""), "serve"]
        stdinEnabled: true
        running: true
        stdout: SplitParser { onRead: line => root.receive(line) }
        // Never mirror protocol bodies or exception lines into shell logs.
        stderr: SplitParser { onRead: root.message = "Clipboard service encountered an error." }
        onStarted: {
            root.started = true;
            root.invalidate();
            root.send(root.opened ? "list" : "hide", root.opened ? { query: root.query } : {});
        }
        onExited: {
            root.started = false; root.ready = false;
            root.invalidate();
            root.count = 0;
            root.message = "Clipboard service stopped. History was discarded; reconnecting…";
            restart.restart();
        }
    }
    property Timer restart: Timer { interval: 2000; onTriggered: worker.running = true }
}
