import QtQuick
import Quickshell
import "." as Atelier

ShellRoot {
    id: fixture
    property string panel: "clipboard"
    property var clipboardService: service
    property int completions: 0
    Atelier.ClipboardService {
        id: service
        opened: fixture.panel === "clipboard"
        onCopied: fixture.completions++
    }
    FloatingWindow {
        implicitWidth: 680; implicitHeight: 700
        Atelier.ClipboardPanel { id: picker; shell: fixture; anchors.fill: parent }
    }
    function check(condition, label) {
        if (!condition) {
            console.error("OWNERSHIP_FAILED", label);
            Qt.quit();
        }
    }
    Timer {
        interval: 25; repeat: true; running: true
        property int step: 0
        property int previous: 0
        property int copyID: 0
        onTriggered: {
            switch (step) {
            case 0:
                if (!service.items.length) return;
                previous = service.generation;
                service.search("missing");
                check(!picker.selected && service.searching, "selection during debounce");
                break;
            case 1:
                if (service.debounce.running) return;
                service.receive(JSON.stringify({ type: "state", data: {
                    generation: previous, items: [{ id: "old" }] } }));
                check(!picker.selected && service.searching, "old list accepted");
                picker.choose();
                service.copy("old");
                service.remove("old");
                service.search("current");
                break;
            case 2:
                if (service.searching) return;
                check(picker.selected?.id === "current", "new selection");
                service.copy("old");
                service.remove("old");
                picker.choose();
                previous = service.generation;
                copyID = service.pendingCopy;
                check(service.busy, "copy not pending");
                fixture.panel = "";
                fixture.panel = "clipboard";
                break;
            case 3:
                if (service.searching) return;
                picker.choose();
                service.receive(JSON.stringify({ type: "copied", data: {
                    generation: previous, requestId: copyID } }));
                check(service.busy && !fixture.completions, "late copy consumed new request");
                break;
            case 4:
                if (service.busy) return;
                check(!service.busy && fixture.completions === 1, "current completion lost");
                console.log("OWNERSHIP_OK");
                Qt.quit();
            }
            step++;
        }
    }
    Timer { interval: 4000; running: true; onTriggered: check(false, "timeout") }
}
