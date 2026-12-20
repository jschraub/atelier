import QtQuick
import QtQuick.Layouts

AdaptivePanel {
    id: root
    required property var shell
    property var service: shell.desktopServices || null
    property var microphone: shell.state.microphone || null
    PanelHeader {
        title: "Audio devices"
        backLabel: "Back to sound"
        onBackRequested: shell.open("audio")
        InfoButton {
            id: routing
            panel: root
            Accessible.name: "About audio routing"
            detail: "Changing the default device affects new streams. Use Advanced for per-app routing, profiles and ports."
        }
    }
    HintText { visible: routing.selected; text: routing.detail }
    Label { text: "󰕾  Output"; font.pixelSize: Theme.sectionSize; font.weight: Font.Medium }
    DevicePicker {
        Layout.fillWidth: true
        devices: root.service ? root.service.outputs : []
        available: !!root.service
        emptyTitle: "No audio outputs"
        current: root.service ? root.service.defaultOutput : null
        onPicked: device => root.service.setDefault(device, false)
    }
    Rectangle { Layout.fillWidth: true; height: 1; color: Theme.line }
    RowLayout {
        Layout.fillWidth: true
        Label { text: "󰍬  Microphone"; font.pixelSize: Theme.sectionSize; font.weight: Font.Medium; Layout.fillWidth: true }
        Label {
            visible: !!root.microphone
            text: root.microphone?.muted ? "Muted" : Math.round(level.value) + "%"
            color: root.microphone?.muted ? Theme.accent : Theme.muted
            font.features: ({ "tnum": 1 })
        }
        ActionButton {
            objectName: "microphone-mute"
            text: root.microphone && root.microphone.muted ? "Unmute" : "Mute"
            enabled: !!root.microphone
            disabledHint: "No microphone control is available."
            onClicked: shell.send("mic-mute")
        }
    }
    DevicePicker {
        Layout.fillWidth: true
        devices: root.service ? root.service.inputs : []
        available: !!root.service
        emptyTitle: "No microphones"
        current: root.service ? root.service.defaultInput : null
        onPicked: device => root.service.setDefault(device, true)
    }
    LevelSlider {
        id: level; Layout.fillWidth: true
        visible: !!root.microphone
        enabled: !!root.microphone
        Accessible.name: "Microphone volume"
        Binding { target: level; property: "value"; value: root.microphone ? root.microphone.percent : 0; when: !level.pressed && !apply.running }
        onMoved: apply.restart()
    }
    Timer { id: apply; interval: 80; onTriggered: if (root.microphone) shell.send("mic-volume", { percent: level.value }) }
    ActionButton { Layout.alignment: Qt.AlignRight; text: "Advanced ↗"; onClicked: { shell.send("open", { target: "audio" }); shell.close(); } }
}
