import QtQuick
import Quickshell
import "." as Atelier

ShellRoot {
    id: fixture
    property int receivedCount: 0
    property int failures: 0
    property int stops: 0
    function check(ok, label) {
        if (ok) return;
        console.error("WORKER_FAILED", label);
        Qt.quit();
    }
    Atelier.RequestWorker {
        id: worker
        helper: "fixture.py"
        opened: true
        pollInterval: 100
        onReceived: number => {
            check(!busy && number === [1, 2, 3, 6][receivedCount++], "stale or duplicate reply");
            if (number === 2) {
                opened = false;
                hidden.start();
            } else if (number === 3) {
                check(worker.request("change", { action: "override", requestId: -1 }), "request rejected");
                check(worker.busy && !worker.request("duplicate"), "concurrent request accepted");
            } else if (number === 6) {
                check(failures === 1 && stops === 1, "failure handling");
                console.log("WORKER_OK");
                Qt.quit();
            }
        }
        onInvalid: {
            failures++;
            check(!busy, "malformed reply did not release request");
            worker.refresh();
        }
        onStopped: reason => {
            stops++;
            check(reason === "No provider" && !busy, "provider message lost");
            opened = false;
        }
        onStartedChanged: if (!started) {
            check(!request("change"), "offline action accepted");
            opened = true;
        }
    }
    Timer {
        id: hidden
        interval: 350
        onTriggered: {
            check(!worker.request("change"), "hidden action accepted");
            worker.opened = true;
        }
    }
    Timer { interval: 4000; running: true; onTriggered: check(false, "timeout") }
}
