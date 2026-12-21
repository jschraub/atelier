import QtQuick
import Quickshell
import "." as Atelier

ShellRoot {
    id: fixture
    property int step: 0
    function check(condition, label) {
        if (condition) return;
        console.error("TIMEOUT_FAILED", label);
        Qt.quit();
    }
    Atelier.DisplayService {
        id: service
        Component.onCompleted: {
            transport.statusTimeout = 350;
            transport.actionTimeout = 550;
            transport.pollInterval = 100;
            opened = true;
        }
    }
    Timer {
        interval: 20; repeat: true; running: true
        onTriggered: {
            switch (step) {
            case 0:
                if (!service.message.includes("timed out")) return;
                check(!service.busy && !service.started && !service.available, "read timeout");
                service.refresh();
                break;
            case 1:
                if (!service.available || service.busy) return;
                service.review("fixture", "scale", 2, "");
                break;
            case 2:
                if (!service.status.review || service.busy) return;
                service.apply();
                check(service.busy, "apply was not sent");
                service.opened = false;
                break;
            case 3:
                if (service.busy) return;
                check(!service.available && !service.status.review && service.message.includes("unknown"),
                      "interrupted review was retained");
                service.apply();
                settle.start();
                break;
            case 4:
                if (settle.running) return;
                check(!service.started && !service.available && service.message.includes("unknown"),
                      "late reply or exit overwrote timeout");
                service.opened = true;
                break;
            case 5:
                if (service.busy || !service.available) return;
                check(service.status.marker === 5 && !service.status.review, "reconnect did not read status");
                console.log("TIMEOUT_OK");
                Qt.quit();
            }
            step++;
        }
    }
    Timer { id: settle; interval: 350 }
    Timer { interval: 5000; running: true; onTriggered: check(false, "fixture deadline") }
}
