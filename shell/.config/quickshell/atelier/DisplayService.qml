import QtQuick

QtObject {
    id: root
    property alias opened: worker.opened
    readonly property bool started: worker.started
    readonly property bool busy: worker.busy
    property bool available: false
    property var status: ({ outputs: [], power: [], review: null, supported: false })
    property string message: ""
    function refresh() { worker.refresh(); }
    function review(output, operation, value, reference) {
        if (available && status.supported)
            worker.request("review", { output, operation, value, reference: reference || "" });
    }
    function apply() {
        if (available && status.supported && status.review)
            worker.request("apply", { reviewId: status.review.id });
    }
    function cancel() { worker.request("cancel"); }
    function fail(reason) {
        available = false;
        status = Object.assign({}, status, { review: null });
        message = reason;
    }
    readonly property RequestWorker transport: RequestWorker {
        id: worker
        helper: "displays.py"
        actionTimeout: 90000 // Apply can require twelve compositor readbacks.
        pollInterval: 3000
        onRequesting: root.message = ""
        onReceived: data => {
            if (!Array.isArray(data?.outputs) || !Array.isArray(data.power)) { worker.invalid(); return; }
            // Preserve selector models and keyboard focus across identical polls.
            if (JSON.stringify(data) !== JSON.stringify(root.status)) root.status = data;
            root.available = true;
            root.message = data.message || "";
        }
        onRejected: reason => root.fail(reason)
        onInvalid: root.fail("Invalid display response. Refresh to reconnect; no change was retried.")
        onDiagnostic: root.message = "Display helper error. Refresh to inspect actual outputs."
        onStopped: reason => root.fail(reason || "Display connection stopped. The last result is unknown. Refresh to inspect outputs; no change will be replayed.")
    }
}
