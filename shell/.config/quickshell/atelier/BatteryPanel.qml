import QtQuick
import QtQuick.Layouts

AdaptivePanel {
    id: root
    required property var shell
    readonly property var service: shell.batteryService
    readonly property var status: service.status || {}
    readonly property var batteries: status.batteries || []
    readonly property var chargers: status.chargers || []
    readonly property var profiles: status.profiles || {}
    readonly property var drivers: profiles.drivers || {}
    readonly property bool idle: service.available && !service.busy && !status.terminal_active
    readonly property string blocked: status.terminal_active ? "Finish the terminal review first."
        : service.busy ? "Reading battery status…" : "Refresh to reconnect."
    property bool expanded: false
    function focusInitial() { header.refreshButton.forceActiveFocus(Qt.TabFocusReason); }
    function estimate(b) {
        if (!b.seconds) return b.status === "Full" ? "Fully charged" : "Estimate unavailable";
        const minutes = Math.max(1, Math.round(b.seconds / 60));
        const duration = [minutes >= 60 ? Math.floor(minutes / 60) + "h" : "", minutes % 60 ? minutes % 60 + "m" : ""].filter(Boolean).join(" ");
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

    PanelHeader {
        id: header
        title: "Battery and charging"
        refreshName: "battery-refresh"
        refreshLabel: "Refresh battery status"
        busy: root.service.busy
        onRefreshRequested: root.service.refresh()
        InfoButton {
            panel: root
            id: overview
            objectName: "battery-info"
            Accessible.name: "About battery readings"
            detail: "Estimates use the current rate and charge target. Readings refresh every 15 seconds. Only selecting a control changes settings."
        }
    }
    HintText { visible: overview.selected; text: overview.detail }
    HintText {
        visible: service.available && !root.batteries.length
        text: "No system battery detected."
    }
    HintText {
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
                    font.pixelSize: Theme.metricSize; font.weight: Font.DemiBold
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
                Rectangle {
                    objectName: "charge-target-" + charge.b.name
                    visible: !!charge.b.limit_supported && charge.b.limit > 0 && charge.b.limit < 100
                    x: parent.width * (charge.b.limit || 0) / 100 - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: 2; height: 13; radius: 1; color: Theme.text
                    Accessible.ignored: true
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
                        Accessible.selected: selected
                        disabledHint: selected ? "Current charge limit." : root.blocked
                        enabled: root.idle && !selected
                        Accessible.name: "Review " + charge.b.name + " charge limit " + modelData + " percent"
                        onClicked: root.service.limit(charge.b.name, modelData)
                    }
                }
            }
            HintText {
                visible: !!charge.b.limit_supported
                text: "Requires terminal review and sudo approval. Persistence depends on firmware."
                font.pixelSize: 12
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { text: "Power profile"; font.pixelSize: Theme.sectionSize; font.weight: Font.Medium; Layout.fillWidth: true }
        InfoButton {
            panel: root
            id: profileInfo
            objectName: "battery-profile-info"
            Accessible.name: "About power profiles"
            detail: ({
                balanced: "Balanced adjusts performance to the workload.",
                performance: "Performance prioritizes speed over battery life.",
                "power-saver": "Power saver reduces energy use to extend battery life."
            }[root.profiles.active] || "Available profiles depend on the power management service.")
                + (root.driverSummary(root.profiles.active) ? "\n" + root.driverSummary(root.profiles.active) : "")
        }
    }
    HintText { visible: profileInfo.selected; text: profileInfo.detail }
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
                Accessible.selected: selected
                disabledHint: selected ? "Current power profile." : root.blocked
                enabled: root.idle && !selected
                Accessible.name: "Select " + text + " power profile"
                onClicked: root.service.profile(modelData)
            }
        }
    }
    HintText {
        visible: !root.profiles.available
        text: root.profiles.error || "Reading power profile capabilities…"
    }
    HintText {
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
                InfoButton {
                    panel: root
                    id: healthInfo
                    objectName: "battery-health-info-" + health.b.name
                    Accessible.name: "About " + health.b.name + " health"
                    detail: health.b.name + (health.b.model ? " · " + health.b.model : "")
                        + "\nHealth compares full charge capacity with the original design capacity. A cycle is one full battery’s worth of use."
                }
            }
            HintText { visible: healthInfo.selected; text: healthInfo.detail }
        }
    }
    ActionButton {
        objectName: "battery-details"
        visible: root.batteries.length + root.chargers.length + (root.profiles.options || []).length > 0
        text: (root.expanded ? Icons.expand : Icons.forward) + "  Hardware details"
        Accessible.name: "Hardware details"
        selected: root.expanded; accessibleToggle: true
        onClicked: root.expanded = !root.expanded
    }
    ColumnLayout {
        visible: root.expanded
        Layout.fillWidth: true
        spacing: 8
        Repeater {
            model: root.batteries
            ColumnLayout {
                id: device
                required property var modelData
                Layout.fillWidth: true
                Label { text: device.modelData.name + (device.modelData.model ? " · " + device.modelData.model : ""); Layout.fillWidth: true }
                DetailRow { label: "Power"; value: device.modelData.watts == null ? "Unavailable" : device.modelData.watts + " W" }
                DetailRow { label: "Charge limit"; value: device.modelData.limit_supported ? device.modelData.limit + "%" : "Unsupported" }
                DetailRow { visible: device.modelData.start != null; label: "Start threshold"; value: device.modelData.start + "%" }
            }
        }
        Label { visible: root.chargers.length > 0; text: "External power" }
        Repeater {
            model: root.chargers
            DetailRow {
                required property var modelData
                label: modelData.name
                value: modelData.online == null ? "Unknown" : modelData.online ? "Connected" : "Disconnected"
            }
        }
        Repeater {
            model: root.profiles.options || []
            ColumnLayout {
                id: profile
                required property string modelData
                readonly property var dataFields: root.drivers[modelData] || {}
                Layout.fillWidth: true
                Label { text: root.profileName(profile.modelData) + (profile.modelData === root.profiles.active ? " · Active" : "") }
                DetailRow { visible: !!value; label: "CPU"; value: profile.dataFields.CpuDriver || "" }
                DetailRow { visible: !!value; label: "Platform"; value: profile.dataFields.PlatformDriver || "" }
                DetailRow { visible: !!value; label: "Driver"; value: profile.dataFields.Driver || (root.driverSummary(profile.modelData) ? "" : "Unavailable") }
                DetailRow { visible: !!value && value !== "no"; label: "Degraded"; value: profile.dataFields.Degraded || "" }
            }
        }
    }
}
