import QtQuick
import Quickshell
import "." as Atelier
import "LayoutChecks.js" as Layout

ShellRoot {
    QtObject {
        id: fake
        readonly property var batteryService: snapshot
        readonly property var displayService: snapshot
        readonly property var healthService: snapshot
        readonly property var updateService: snapshot
    }
    QtObject {
        id: snapshot
        readonly property string identifier: "fixture".repeat(14)
        readonly property bool started: true
        readonly property bool busy: matrix.step % 3 === 0
        readonly property bool stale: matrix.step % 3 === 1
        readonly property bool available: !stale
        readonly property bool terminalOpen: false
        readonly property string checkedAt: ""
        readonly property string message: stale ? "Status unavailable for " + identifier : ""
        readonly property var setupAudit: ({ available: true, counts: { DRIFT: 12, OK: 182, UNKNOWN: 4 } })
        readonly property var status: ({
            machine: identifier, checked_at: "2026-11-29T12:00:00Z", counts: setupAudit.counts,
            blockers: [identifier], verified_current_checkout: false,
            profiles: { available: true, active: "balanced", options: ["power-saver", "balanced", "performance"] },
            batteries: [{ name: "BAT0", percent: 100, status: "Charging", limit_supported: true,
                          limit: 100, limit_choices: [60, 80, 100] }],
            supported: true, outputs: [{ name: "DP-1", description: identifier, x: 0, y: 0, enabled: true,
                dpms: true, scale: 1, width: 1920, height: 1080, refresh: 60, modes: ["1920x1080@60"] }],
            review: available && !busy ? { summary: identifier } : null
        })
    }
    FloatingWindow {
        implicitWidth: 800; implicitHeight: 760
        Atelier.UpdatePanel { id: updates; shell: fake; width: matrix.size; height: 580 }
        Atelier.HealthPanel { id: health; shell: fake; width: matrix.size }
        Atelier.DisplayPanel { id: displays; shell: fake; width: matrix.size }
        Atelier.BatteryPanel { id: battery; shell: fake; width: Math.min(520, matrix.size) }
    }
    Timer {
        id: matrix
        property int step: 0
        readonly property int size: [408, 568, 700][Math.floor(step / 3)]
        interval: 100; repeat: true; running: true
        onTriggered: {
            for (const panel of [updates, health, displays, battery]) {
                const errors = Layout.overflow(panel);
                if (errors.length) console.error("OVERFLOW", panel, step, JSON.stringify(errors));
            }
            if (step < 8) step++;
            else {
                console.log("DESKTOP_LAYOUT_OK");
                Qt.quit();
            }
        }
    }
}
