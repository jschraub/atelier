import QtQuick

QtObject {
    id: root
    property alias opened: worker.opened
    readonly property bool started: worker.started
    readonly property bool busy: worker.busy
    property bool available: false
    property bool terminalOpen: false
    property var status: ({})
    property var setupAudit: ({ available: false, can_apply: false })
    property string checkedAt: ""
    property string message: ""
    readonly property bool idle: available && !terminalOpen && !status.update_active
    function refresh() { worker.refresh(); }
    function check() { if (idle && status.can_check) worker.request("check"); }
    function update() { if (idle && status.can_update) worker.request("update"); }
    function applySetup() { if (idle && setupAudit.can_apply) worker.request("apply-setup"); }
    function configureSetup() { if (idle) worker.request("configure-setup"); }
    function setup(action) {
        if (idle && status.can_update && /^setup-[a-z0-9-]+$/.test(action || "")
                && (status.setup_options || []).some(step => step.id === action && step.ready))
            worker.request(action);
    }
    function fail(reason) { available = false; message = reason; }
    readonly property RequestWorker transport: RequestWorker {
        id: worker
        helper: "update_bridge.py"
        timeoutHint: "Check any open update or setup terminal."
        statusTimeout: 150000
        actionTimeout: 210000 // Online check plus local setup audit.
        pollInterval: root.terminalOpen || root.status.update_active ? 8000 : 0
        onRequesting: root.message = ""
        onReceived: data => {
            if (!data?.status || typeof data.status !== "object" || Array.isArray(data.status)) {
                worker.invalid();
                return;
            }
            root.status = data.status;
            root.setupAudit = data.setup_audit || { available: false, can_apply: false,
                error: "The running updater does not support machine-profile audits. Reload Atelier to load the updated helper." };
            root.terminalOpen = !!data.terminal_active;
            root.checkedAt = data.checked_at || "";
            root.available = true;
            root.message = data.message || "";
        }
        onRejected: reason => root.message = reason
        onInvalid: root.fail("Invalid updater response. Refresh to reconnect. No action was retried.")
        onDiagnostic: root.message = "Desktop updater encountered an error. No action was retried."
        onStopped: reason => root.fail(reason || "Update connection stopped. A launched terminal may still be running. Refresh to read status; no action will be replayed.")
    }
}
