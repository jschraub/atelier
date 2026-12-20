import QtQuick
import QtQuick.Layouts

AdaptivePanel {
    id: root
    required property var shell
    readonly property var service: shell.displayService
    readonly property var status: service.status
    readonly property var outputs: status.outputs || []
    property string selectedName: ""
    property string operation: "mode"
    property bool details: false
    readonly property var output: outputs.find(o => o.name === selectedName) || outputs[0] || null
    readonly property var active: outputs.filter(o => o.enabled && o.width && o.height)
    readonly property var references: active.filter(o => o.dpms && o.name !== output?.name)
    readonly property bool mirrored: outputs.some(o => o.mirror && o.mirror !== "none")
    readonly property bool idle: service.available && !service.busy && status.supported && !status.review && !mirrored
    readonly property bool awake: !!output && output.enabled && output.dpms
    readonly property var modes: output ? output.modes : []
    readonly property var resolutions: Array.from(new Set(modes.map(m => m.split("@")[0])))
    readonly property var rates: modes.filter(m => m.startsWith(resolutions[resolution.currentIndex] + "@"))
    readonly property var scales: [1, 1.25, 1.5, 1.75, 2, 2.5, 3]
    readonly property string change: awake ? operation : "enabled"
    function focusInitial() { header.refreshButton.forceActiveFocus(Qt.TabFocusReason); }
    function outputIndex(name) { return outputs.findIndex(o => o.name === name); }
    function displayName(o) { return o.internal ? "Laptop display" : o.description || "External display"; }
    function widthOf(o) { return o.logical_width || o.width / o.scale; }
    function heightOf(o) { return o.logical_height || o.height / o.scale; }
    function refreshOf(mode) { return parseFloat(mode.split("@")[1]); }
    function selectOutput(name) {
        selectedName = name;
        operation = "mode";
    }
    onOutputsChanged: if (!outputs.some(o => o.name === selectedName)) selectOutput(outputs[0]?.name || "")
    function review() {
        if (!idle || !output) return;
        const value = change === "mode" ? rates[rate.currentIndex] : change === "scale" ? scales[scaleField.currentIndex]
            : change === "position" ? ["right", "left", "above", "below"][relation.currentIndex] : !output.enabled;
        service.review(output.name, change, value, change === "position" ? reference.currentText : "");
    }
    PanelHeader {
        id: header
        title: "Docking and displays"
        refreshName: "display-refresh"; refreshLabel: "Refresh displays"
        busy: root.service.busy
        onRefreshRequested: root.service.refresh()
        InfoButton {
            id: policy
            panel: root
            Accessible.name: "About display changes"
            detail: "Review one change at a time. Changes last for this session. Lid, suspend and hotplug rules can override them."
        }
    }
    HintText { visible: policy.selected; text: policy.detail }
    HintText {
        text: (service.available ? "" : "Stale / unavailable · ") + "Lid: " + (status.lid || "unknown")
            + "   ·   External displays: " + outputs.filter(o => !o.internal).length
            + "   ·   " + ((status.power || []).some(p => p.online) ? "External power connected"
                : status.power?.length && status.power.every(p => p.online === false) ? "External power disconnected" : "Power unknown")
    }
    HintText {
        visible: !status.supported || root.mirrored
        text: root.mirrored ? "Mirrored layouts are read-only." : status.reason || "Reading display capabilities…"
        color: Theme.accent
    }
    Rectangle {
        id: map
        visible: root.active.length > 0
        Layout.fillWidth: true; implicitHeight: 154
        radius: 10; color: Theme.background; clip: true
        readonly property real leftEdge: visible ? Math.min(...root.active.map(o => o.x)) : 0
        readonly property real topEdge: visible ? Math.min(...root.active.map(o => o.y)) : 0
        readonly property real spanX: visible ? Math.max(...root.active.map(o => o.x + root.widthOf(o))) - leftEdge : 1
        readonly property real spanY: visible ? Math.max(...root.active.map(o => o.y + root.heightOf(o))) - topEdge : 1
        readonly property real factor: Math.max(0, Math.min((width - 32) / spanX, (height - 32) / spanY))
        Repeater {
            model: root.active
            ActionButton {
                id: monitor
                required property var modelData
                objectName: "display-map-" + modelData.name
                x: (map.width - map.spanX * map.factor) / 2 + (modelData.x - map.leftEdge) * map.factor + 2
                y: (map.height - map.spanY * map.factor) / 2 + (modelData.y - map.topEdge) * map.factor + 2
                width: Math.max(1, root.widthOf(modelData) * map.factor - 4)
                height: Math.max(1, root.heightOf(modelData) * map.factor - 4)
                clip: true
                horizontalPadding: 2
                text: String(root.outputIndex(modelData.name) + 1)
                hint: root.displayName(modelData) + " · " + modelData.name
                Accessible.name: hint
                selected: root.output?.name === modelData.name
                Accessible.selected: selected
                enabled: !root.status.review
                background: Rectangle {
                    radius: 6
                    color: monitor.selected ? Theme.raised : monitor.hovered ? Theme.hover : Theme.panel
                    border.color: monitor.visualFocus ? Theme.accent : Theme.line
                    Rectangle {
                        visible: monitor.selected
                        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                        width: parent.width * 0.5; height: 3; radius: 1; color: Theme.accent
                    }
                }
                onClicked: root.selectOutput(modelData.name)
            }
        }
    }
    EmptyState { visible: service.available && !outputs.length; title: "No displays detected"; Layout.fillWidth: true }
    SelectField {
        objectName: "display-output"; Layout.fillWidth: true
        visible: !!root.output; enabled: !root.status.review
        Accessible.name: "Display to configure"
        model: root.outputs.map((o, i) => (i + 1) + "   " + root.displayName(o) + " · " + o.name
            + (!o.enabled ? " · Disabled" : !o.dpms ? " · Asleep" : ""))
        currentIndex: root.outputIndex(root.output?.name)
        onActivated: index => root.selectOutput(root.outputs[index].name)
    }
    HintText {
        visible: !!output && output.enabled
        text: visible ? output.width + " × " + output.height + "   ·   " + Number(output.refresh.toFixed(2))
            + " Hz   ·   " + Math.round(output.scale * 100) + "% scale" : ""
    }
    Flow {
        visible: root.awake && !root.status.review && root.status.supported && !root.mirrored
        Layout.fillWidth: true; spacing: 5
        Repeater {
            model: ["mode", "scale", "position", "enabled"]
            ActionButton {
                required property string modelData
                objectName: "display-edit-" + modelData
                text: ({ mode: "Resolution & refresh", scale: "Scale", position: "Position", enabled: "Disable" })[modelData]
                selected: root.operation === modelData
                enabled: modelData !== "position" || root.references.length > 0
                disabledHint: "Connect another active display to adjust placement."
                onClicked: root.operation = modelData
            }
        }
    }
    RowLayout {
        visible: !!root.output && !root.status.review && root.status.supported && !root.mirrored
        Layout.fillWidth: true
        SelectField {
            id: resolution; objectName: "display-mode"; Layout.fillWidth: true
            visible: root.change === "mode"
            Accessible.name: "Resolution"
            model: root.resolutions.map(r => r.replace("x", " × "))
            currentIndex: root.output ? Math.max(0, root.resolutions.indexOf(root.output.width + "x" + root.output.height)) : -1
        }
        SelectField {
            id: rate; objectName: "display-rate"; Layout.fillWidth: true
            visible: root.change === "mode"
            Accessible.name: "Refresh rate"
            model: root.rates.map(m => root.refreshOf(m) + " Hz")
            currentIndex: root.output ? Math.max(0, root.rates.findIndex(m => Math.abs(root.refreshOf(m) - root.output.refresh) < 0.01)) : -1
        }
        SelectField {
            id: scaleField; objectName: "display-scale"; Layout.fillWidth: true
            visible: root.change === "scale"
            Accessible.name: "Display scale"
            model: root.scales.map(v => v * 100 + "%")
            currentIndex: root.output ? root.scales.indexOf(root.output.scale) : -1
        }
        SelectField {
            id: relation; objectName: "display-relation"; Layout.fillWidth: true
            visible: root.change === "position"
            Accessible.name: "Relative display position"; model: ["Right of", "Left of", "Above", "Below"]
        }
        SelectField {
            id: reference; objectName: "display-reference"; Layout.fillWidth: true
            visible: root.change === "position"
            Accessible.name: "Reference display"; model: root.references.map(o => o.name)
        }
        Label {
            visible: root.change === "enabled"; Layout.fillWidth: true
            text: root.output?.enabled ? "Disable this display" : "Enable this display"
        }
        ActionButton {
            objectName: "display-review-" + root.change
            text: "Review change"; primary: true
            enabled: root.idle && !!root.output && (root.change === "mode" ? !!root.rates[rate.currentIndex]
                : root.change === "scale" ? scaleField.currentIndex >= 0 : root.change !== "position" || !!reference.currentText)
            onClicked: root.review()
        }
    }
    HintText {
        visible: !!status.review
        text: status.review ? status.review.summary + "\nThis session only. Displays may briefly go blank or windows may move." : ""
        color: Theme.accent
    }
    RowLayout {
        visible: !!root.status.review
        Layout.alignment: Qt.AlignRight
        ActionButton { objectName: "display-cancel"; text: "Cancel"; enabled: !service.busy; onClicked: service.cancel() }
        ActionButton {
            objectName: "display-apply"; text: "Apply reviewed change"; primary: true
            enabled: service.available && !service.busy && root.status.supported && !root.mirrored && !!root.status.review
            onClicked: service.apply()
        }
    }
    HintText { visible: !!service.message; text: service.message; color: service.available ? Theme.accent : Theme.dangerText }
    ActionButton {
        objectName: "display-details"; accessibleToggle: true; selected: root.details
        text: (selected ? Icons.expand : Icons.forward) + "  Hardware details"
        onClicked: root.details = !root.details
    }
    ColumnLayout {
        visible: root.details; Layout.fillWidth: true
        DetailRow { label: "Display"; value: root.output?.description || "Unavailable" }
        DetailRow { label: "Coordinates"; value: root.output ? root.output.x + ", " + root.output.y : "Unavailable" }
        DetailRow { label: "Color"; value: root.output ? root.output.color + " · " + root.output.format : "Unavailable" }
        DetailRow { label: "Mirror"; value: root.output?.mirror || "None" }
        Repeater {
            model: root.status.power || []
            DetailRow {
                required property var modelData
                label: modelData.name
                value: modelData.online == null ? "Unknown" : modelData.online ? "Connected" : "Disconnected"
            }
        }
    }
}
