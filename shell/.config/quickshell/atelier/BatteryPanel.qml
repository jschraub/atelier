import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: root
    required property var shell
    readonly property var service: shell.batteryService
    readonly property var status: service.status || {}
    readonly property var batteries: status.batteries || []
    readonly property var chargers: status.chargers || []
    readonly property var profiles: status.profiles || {}
    readonly property var drivers: profiles.drivers || {}
    readonly property bool idle: service.available && !service.busy && !status.terminal_active
    readonly property int panelHeight: Math.ceil(implicitHeight) + 40
    property Item pinned: null
    property bool expanded: false
    spacing: 10

    function focusInitial() { refreshButton.forceActiveFocus(Qt.TabFocusReason); }
    function dismiss() {
        if (!pinned) return false;
        pinned = null;
        return true;
    }
    function estimate(b) {
        if (!b.seconds) return b.status === "Full" ? "Fully charged" : "Estimate unavailable";
        const minutes = Math.max(1, Math.round(b.seconds / 60));
        const duration = (minutes >= 60 ? Math.floor(minutes / 60) + "h " : "") + minutes % 60 + "m";
        if (b.status !== "Charging") return duration + " remaining";
        return duration + (b.limit_supported && b.limit < 100 ? " until " + b.limit + "%" : " until full");
    }
    function profileName(name) {
        return ({ "power-saver": "Power saver", balanced: "Balanced", performance: "Performance" })[name] || name;
    }
    function driverSummary(name) {
        const d = drivers[name] || {};
        return [d.CpuDriver && "CPU: " + d.CpuDriver, d.PlatformDriver && "Platform: " + d.PlatformDriver,
            d.Driver && "Driver: " + d.Driver].filter(Boolean).join("  ·  ");
    }
    function hardwareText() {
        const groups = [];
        for (const b of batteries) {
            groups.push([b.name + (b.model ? "  ·  " + b.model : ""),
                "Power: " + (b.watts == null ? "Unavailable" : b.watts + " W"),
                "Charge limit: " + (b.limit_supported ? b.limit + "%" : "Unsupported"),
                b.start != null && "Start threshold: " + b.start + "%"].filter(Boolean).join("\n"));
        }
        if (chargers.length) groups.push("External power\n" + chargers.map(c => c.name + "  ·  "
            + (c.online == null ? "Unknown" : c.online ? "Connected" : "Disconnected")).join("\n"));
        for (const name of profiles.options || []) {
            const degraded = (drivers[name] || {}).Degraded;
            groups.push([profileName(name) + (name === profiles.active ? "  ·  Active" : ""),
                driverSummary(name) || "Driver unavailable", degraded && "Degraded: " + degraded].filter(Boolean).join("\n"));
        }
        return groups.join("\n\n");
    }

    component Note: Label {
        Layout.fillWidth: true
        color: Theme.muted
        wrapMode: Text.Wrap
        elide: Text.ElideNone
    }
    component Info: ActionButton {
        required property string explanation
        property bool dismissed: false
        text: "󰋽"
        textColor: Theme.muted
        selected: root.pinned === this
        accessibleToggle: true
        hint: selected || dismissed ? "" : explanation
        onSelectedChanged: if (!selected) dismissed = true
        onHoveredChanged: if (hovered) dismissed = false
        onVisualFocusChanged: if (visualFocus) dismissed = false
        Accessible.description: explanation
        onClicked: root.pinned = selected ? null : this
    }
    Shortcut { sequence: "Alt+R"; enabled: refreshButton.enabled; autoRepeat: false; onActivated: service.refresh() }
    RowLayout {
        Layout.fillWidth: true
        Label { text: "Battery and charging"; font.pixelSize: 22; font.weight: Font.DemiBold; Layout.fillWidth: true }
        ActionButton {
            id: refreshButton
            objectName: "battery-refresh"
            text: "󰑐"
            hint: "Refresh battery status"; hintShortcut: "Alt+R"; showShortcut: true
            Accessible.name: hint
            enabled: !service.busy
            onClicked: service.refresh()
        }
        Info {
            id: overview
            objectName: "battery-info"
            Accessible.name: "About battery readings"
            explanation: "Estimates use the current rate and charge target. Readings refresh every 15 seconds. Only selecting a control changes settings."
        }
    }
    Note { visible: overview.selected; text: overview.explanation }
    Note {
        visible: service.available && !root.batteries.length
        text: "No system battery detected."
    }
    Note {
        visible: !!service.message
        text: service.message
        color: service.available ? Theme.accent : Theme.dangerText
    }
    Repeater {
        model: root.batteries.length
        ColumnLayout {
            id: charge
            required property int index
            readonly property var b: root.batteries[index] || {}
            readonly property bool low: b.percent != null && b.percent <= 15 && b.status === "Discharging"
            Layout.fillWidth: true
            spacing: 6
            RowLayout {
                Layout.fillWidth: true
                Label {
                    text: (charge.b.status === "Charging" ? "󰂄  " : "󰁹  ")
                        + (charge.b.percent == null ? "—" : charge.b.percent + "%")
                    font.pixelSize: 26; font.weight: Font.DemiBold
                    color: charge.low ? Theme.dangerText : Theme.text
                }
                Label { visible: root.batteries.length > 1; text: charge.b.name || ""; color: Theme.muted }
                Item { Layout.fillWidth: true }
                Label {
                    text: charge.low ? "Low battery · Discharging" : charge.b.status || "Unknown"
                    color: charge.low ? Theme.dangerText : charge.b.status === "Charging" ? Theme.accent : Theme.text
                }
            }
            Rectangle {
                visible: charge.b.percent != null
                Layout.fillWidth: true; implicitHeight: 7; radius: 4; color: Theme.line
                Rectangle {
                    height: parent.height; width: parent.width * (charge.b.percent || 0) / 100
                    radius: parent.radius
                    color: charge.low ? Theme.danger : charge.b.status === "Full" ? Theme.good : Theme.accent
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Label { text: root.estimate(charge.b); color: Theme.muted; Layout.fillWidth: true }
                Label {
                    visible: charge.index === 0 && root.chargers.length > 0
                    text: root.chargers.some(c => c.online) ? "External power connected"
                        : root.chargers.some(c => c.online == null) ? "External power unknown" : "On battery"
                    color: Theme.muted
                }
            }
            RowLayout {
                visible: !!charge.b.limit_supported
                Layout.fillWidth: true
                Label { text: "Charge limit · " + charge.b.limit + "%"; Layout.fillWidth: true }
                Repeater {
                    model: charge.b.limit_supported ? charge.b.limit_choices : []
                    ActionButton {
                        required property int modelData
                        objectName: "battery-limit-" + charge.b.name + "-" + modelData
                        text: modelData + "%"
                        selected: charge.b.limit === modelData
                        enabled: root.idle && !selected
                        Accessible.name: "Review " + charge.b.name + " charge limit " + modelData + " percent"
                        onClicked: root.service.limit(charge.b.name, modelData)
                    }
                }
            }
            Note {
                visible: !!charge.b.limit_supported
                text: "Requires terminal review and sudo approval. Persistence depends on firmware."
                font.pixelSize: 12
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { text: "Power profile"; font.pixelSize: 17; font.weight: Font.Medium; Layout.fillWidth: true }
        Info {
            id: profileInfo
            objectName: "battery-profile-info"
            Accessible.name: "About power profiles"
            explanation: ({
                balanced: "Balanced adjusts performance to the workload.",
                performance: "Performance prioritizes speed over battery life.",
                "power-saver": "Power saver reduces energy use to extend battery life."
            }[root.profiles.active] || "Available profiles depend on the power management service.")
                + (root.driverSummary(root.profiles.active) ? "\n" + root.driverSummary(root.profiles.active) : "")
        }
    }
    Note { visible: profileInfo.selected; text: profileInfo.explanation }
    RowLayout {
        visible: !!root.profiles.available
        Layout.fillWidth: true
        uniformCellSizes: true
        Repeater {
            model: root.profiles.options || []
            ActionButton {
                required property string modelData
                objectName: "battery-profile-" + modelData
                Layout.fillWidth: true
                text: root.profileName(modelData)
                selected: root.profiles.active === modelData
                enabled: root.idle && !selected
                Accessible.name: "Select " + text + " power profile"
                onClicked: root.service.profile(modelData)
            }
        }
    }
    Note {
        visible: !root.profiles.available
        text: root.profiles.error || "Reading power profile capabilities…"
    }
    Note {
        text: Object.keys(root.drivers).filter(name => root.drivers[name].Degraded && root.drivers[name].Degraded !== "no")
            .map(name => root.profileName(name) + " degraded: " + root.drivers[name].Degraded.replace(/-/g, " ")).join("\n")
        visible: !!text
        color: Theme.dangerText
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
    Repeater {
        model: root.batteries.length
        ColumnLayout {
            id: health
            required property int index
            readonly property var b: root.batteries[index] || {}
            Layout.fillWidth: true
            RowLayout {
                Layout.fillWidth: true
                Label { text: root.batteries.length > 1 ? health.b.name + " health" : "Battery health"; Layout.fillWidth: true }
                Label {
                    text: (health.b.health == null ? "Unavailable" : health.b.health + "%") + " · "
                        + (health.b.cycles == null ? "Cycles unavailable" : health.b.cycles + " cycles")
                    color: Theme.muted
                }
                Info {
                    id: healthInfo
                    objectName: "battery-health-info-" + health.b.name
                    Accessible.name: "About " + health.b.name + " health"
                    explanation: health.b.name + (health.b.model ? " · " + health.b.model : "")
                        + "\nHealth compares full charge capacity with the original design capacity. A cycle is one full battery’s worth of use."
                }
            }
            Note { visible: healthInfo.selected; text: healthInfo.explanation }
        }
    }
    ActionButton {
        objectName: "battery-details"
        visible: !!diagnostics.text
        text: (root.expanded ? "󰅀" : "󰅂") + "  Hardware details"
        Accessible.name: "Hardware details"
        selected: root.expanded; accessibleToggle: true
        onClicked: root.expanded = !root.expanded
    }
    TextEdit {
        id: diagnostics
        visible: root.expanded
        Layout.fillWidth: true
        text: root.hardwareText()
        readOnly: true; selectByMouse: true
        textFormat: TextEdit.PlainText; wrapMode: TextEdit.Wrap
        font.family: Theme.mono; font.pixelSize: 13
        color: Theme.muted; selectionColor: Theme.accent; selectedTextColor: Theme.background
    }
}
