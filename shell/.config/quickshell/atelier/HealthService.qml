import QtQuick

QtObject {
    id: root
    property alias opened: worker.opened
    readonly property bool started: worker.started
    readonly property bool busy: worker.busy
    property bool available: false
    property var status: ({ findings: [], counts: {}, checked_at: "" })
    property string message: ""
    property double now: Date.now()
    readonly property bool stale: !available || !status.checked_at || !isFinite(Date.parse(status.checked_at))
        || now - Date.parse(status.checked_at) > 60000 || Date.parse(status.checked_at) - now > 5000
    function refresh() { worker.refresh(); }
    function fail(reason) { available = false; message = reason; }
    function checkedStatus(data) {
        const states = ["OK", "DRIFT", "UNKNOWN"];
        if (!Array.isArray(data?.findings) || !data.findings.length || !isFinite(Date.parse(data.checked_at))
                || !data.findings.every(row => states.includes(row?.state)
                    && ["group", "label", "detail", "panel"].every(key => typeof row[key] === "string")))
            return null;
        // Count the findings we actually received, independent of the helper's totals.
        const counts = { OK: 0, DRIFT: 0, UNKNOWN: 0 };
        data.findings.forEach(row => counts[row.state]++);
        return Object.assign({}, data, { counts });
    }
    readonly property RequestWorker transport: RequestWorker {
        id: worker
        helper: "health.py"
        statusTimeout: 150000 // The setup provider alone has a 120 s budget.
        onRequesting: root.message = ""
        onReceived: data => {
            const status = root.checkedStatus(data);
            if (!status) { worker.invalid(); return; }
            root.now = Date.now();
            root.status = status;
            root.available = true;
        }
        onRejected: reason => root.fail(reason)
        onInvalid: root.fail("Invalid health response. Previous results are stale. Refresh to reconnect.")
        onDiagnostic: root.message = "Health helper error. No repair was attempted."
        onStopped: reason => root.fail(reason || "Health connection stopped. Previous results are stale. Refresh to reconnect; no repair was attempted.")
    }
    readonly property Timer clock: Timer {
        interval: 1000; repeat: true; running: root.opened
        onTriggered: root.now = Date.now()
    }
}
