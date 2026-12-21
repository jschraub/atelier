import QtQuick

QtObject {
    id: root
    property alias opened: worker.opened
    readonly property bool started: worker.started
    readonly property bool busy: worker.busy
    property bool available: false
    property var status: ({ batteries: [], chargers: [], profiles: {} })
    property string message: ""
    function refresh() { worker.refresh(); }
    function profile(value) {
        if (available && !status.terminal_active) worker.request("set-profile", { profile: value });
    }
    function limit(name, value) {
        if (available && !status.terminal_active) worker.request("set-limit", { battery: name, limit: value });
    }
    function fail(reason) { available = false; message = reason; }
    readonly property RequestWorker transport: RequestWorker {
        id: worker
        helper: "battery.py"
        timeoutHint: "Check any open charge-limit review terminal."
        pollInterval: 15000
        onRequesting: root.message = ""
        onReceived: data => {
            if (!Array.isArray(data?.batteries) || !data.profiles) { worker.invalid(); return; }
            root.status = data;
            root.available = true;
            root.message = data.message || "";
        }
        onRejected: reason => root.fail(reason)
        onInvalid: root.fail("Invalid battery response. Refresh to reconnect; no action was retried.")
        onDiagnostic: root.message = "Battery helper error. Refresh to inspect settings."
        onStopped: reason => root.fail(reason || "Battery connection stopped. A review terminal may still be open. Refresh to inspect settings; no action will be replayed.")
    }
}
