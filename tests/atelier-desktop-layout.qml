import QtQuick
import QtTest
import Quickshell
import "." as Atelier
import "LayoutChecks.js" as Layout

ShellRoot {
    QtObject {
        id: fake
        property bool preview: false
        property string panel: ""
        property string message: ""
        property bool networkBusy: false
        property var requests: []
        property var desktopServices: ({ players: [{ identity: "Music" }], trayItems: [{}], defaultOutput: { description: "USB speakers" } })
        property var sharingService: ({ active: true, label: "Sharing status unavailable" })
        property var notificationService: alerts
        property var networks: ({ items: [
            { ssid: "Studio", security: "WPA2", connected: true, signal: 85 },
            { ssid: "Guest", security: "WPA3", connected: false, signal: 60 },
            { ssid: "Office", security: "WPA2", connected: false, signal: 35 }
        ], vpns: [], proton: false })
        property var state: ({
            monitors: [{ name: "Fixture", activeWorkspace: { id: 101 } }],
            workspaces: Array.from({ length: 30 }, (_, i) => ({ id: i + 1, windows: 1, monitor: "Fixture" })),
            window: { title: "Long title ".repeat(50) },
            battery: [{ name: "BAT0", percent: 100, status: "Charging" }],
            audio: { percent: 73, muted: false }, awake: { class: "activated", tooltip: "Awake" },
            network: { label: "Studio", kind: "wifi", wifi: true, vpn: "Work", address: "192.0.2.1", signal: 85 },
            bluetooth: { powered: true, connected: [] }
        })
        function send(action) { requests = requests.concat([action]); }
        function open(name) { panel = name; }
    }
    QtObject {
        id: alerts
        property bool dnd: false
        property var history: [
            { app: "Calendar", title: "Meeting in five minutes", body: "Studio", critical: false, received: 1767272400000 },
            { app: "Power", title: "Battery low", body: "Connect a charger.", critical: true, received: 1767272300000 }
        ]
    }
    function find(item, name) {
        if (item.objectName === name) return item;
        for (const child of item.children || []) {
            const result = find(child, name);
            if (result) return result;
        }
        return null;
    }
    function check(ok, label) { if (!ok) throw new Error(label); }
    FloatingWindow {
        id: window
        implicitWidth: 1440; implicitHeight: 810
        color: Atelier.Theme.panel
        TestCase { id: probe; when: false }
        Atelier.BarContent {
            id: bar
            width: 480; height: Atelier.Theme.barHeight
            shell: fake; screen: ({name: "Fixture"})
        }
        Atelier.NetworkPanel { id: network; shell: fake; x: 20; y: 190; width: 380 }
        Atelier.AudioPanel { id: sound; shell: fake; x: 465; y: 70; width: 380 }
        Atelier.CalendarPanel {
            id: calendar
            x: 465; y: 320; width: 380
            today: new Date(2024, 0, 31)
        }
        Atelier.NotificationCenter { id: center; service: alerts; x: 915; y: 70; width: 380 }
        Atelier.OsdContent { id: osd; kind: "volume"; muted: false; percent: 73; width: 300; height: 88; x: 20; y: 70 }
        Timer {
            interval: 150; running: true; repeat: true
            property int step: 0
            property var widths: [480, 640, 959, 960, 1280, 1440]
            onTriggered: {
                try {
                    if (step < widths.length) {
                        const strip = find(bar, "workspace-strip");
                        const active = find(bar, "workspace-101");
                        const controls = find(bar, "bar-controls");
                        check(strip.x + strip.width <= controls.x && strip.width >= active.width, "workspace collision " + bar.width);
                        check(active.x >= strip.contentX - 1 && active.x + active.width <= strip.contentX + strip.width + 1, "active workspace clipped " + bar.width);
                        check(find(bar, "applications-caption").visible === (bar.width >= 960), "caption");
                        check(find(bar, "sharing-control").visible, "missing sharing control");
                        check(controls.x + controls.width <= bar.width, "controls overflow");
                        const title = find(bar, "window-title");
                        check(!title.visible || title.x + title.width <= controls.x, "title overlap");
                        if (++step < widths.length) bar.width = widths[step];
                        return;
                    }
                    if (step++ === widths.length) {
                        for (const surface of [network, sound, calendar, center]) {
                            const errors = Layout.overflow(surface);
                            check(!errors.length, "OVERFLOW " + surface + JSON.stringify(errors));
                        }
                        check(!fake.requests.length, "render sent a request");
                        const fill = find(osd, "osd-fill");
                        const image = probe.grabImage(window.contentItem);
                        const point = fill.mapToItem(window.contentItem, 0, fill.height / 2);
                        const scale = window.screen.devicePixelRatio;
                        const y = Math.round(point.y * scale);
                        const first = Math.round((point.x + fill.parent.width * 0.70) * scale);
                        const last = Math.round((point.x + fill.parent.width * 0.76) * scale);
                        check(image.red(first, y) > image.red(last, y) + 50, "OSD fill boundary");
                        osd.kind = "microphone"; osd.muted = true;
                        check(find(osd, "osd-value").text === "Muted", "mic mute");
                        osd.kind = "brightness";
                        check(find(osd, "osd-value").text === "73%", "brightness");
                        sound.focusInitial();
                        check(find(sound, "volume-slider").activeFocus, "volume focus");
                        find(center, "notifications-dnd").clicked();
                        check(alerts.dnd && alerts.history.length === 2, "DND changed history");
                        find(network, "network-1").clicked();
                        const field = find(network, "wifi-password");
                        check(field.visible && field.echoMode === TextInput.Password, "unmasked password");
                        field.text = "fixture-only";
                        check(network.dismiss() && !field.text, "password retained");
                        find(network, "network-2").clicked();
                        check(!field.text && network.target.ssid === "Office", "password transferred");
                        network.dismiss();
                        return;
                    }
                    if (step === widths.length + 2) {
                        const strip = find(bar, "workspace-strip");
                        check(strip.contentX > 0, "expected overflow before scrolling");
                        strip.contentX = 0;
                        fake.state = Object.assign({}, fake.state, {window: {title: "Updated title"}});
                        check(find(network, "network-2").activeFocus, "return to networks");
                        calendar.focusInitial();
                        return;
                    }
                    if (step === widths.length + 3) {
                        check(find(bar, "workspace-strip").contentX === 0, "title update reset workspace scroll");
                        fake.state = Object.assign({}, fake.state, {workspaces: []});
                        probe.keyClick(Qt.Key_PageDown);
                        check(calendar.selected.getDate() === 29 && calendar.days.length === 35, "leap month");
                        return;
                    }
                    check(!fake.requests.length, "unexpected mutation");
                    check(find(bar, "window-title").visible, "title did not return when workspaces closed");
                    check(find(calendar, "calendar-date-2024-02-29").activeFocus, "month focus");
                    console.log("DESKTOP_LAYOUT_OK");
                } catch (error) {
                    console.error("DESKTOP_LAYOUT_FAILED", error, error.stack);
                }
                Qt.quit();
            }
        }
    }
}
