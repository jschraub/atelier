import QtQuick
import QtQuick.Layouts

AdaptivePanel {
    id: root
    required property var shell
    property var audio: shell.state.audio
    readonly property var output: shell.desktopServices?.defaultOutput
    function focusInitial() { (audio ? volume : devices).forceActiveFocus(Qt.TabFocusReason); }
    PanelHeader {
        title: "Sound"
        ActionButton {
            objectName: "sound-mute"
            text: root.audio?.muted ? "󰕾  Unmute" : "󰝟  Mute"
            enabled: !!root.audio; disabledHint: "No output volume control is available."
            onClicked: shell.send("mute")
        }
        InfoButton {
            id: about
            panel: root; Accessible.name: "About sound controls"
            detail: "Scroll the slider or topbar volume control for 5% steps. Change the default device or adjust microphone volume in Devices & mic."
        }
    }
    HintText { visible: about.selected; text: about.detail }
    RowLayout {
        visible: !!root.audio
        Layout.fillWidth: true
        ColumnLayout {
            Layout.fillWidth: true
            Label { text: root.output?.description || root.output?.nickname || "Default output"; Layout.fillWidth: true; font.weight: Font.Medium }
            HintText { visible: !!root.audio?.muted; text: "Output muted" }
        }
        Label { text: Math.round(volume.value) + "%"; font.pixelSize: Theme.metricSize; color: root.audio?.muted ? Theme.muted : Theme.accent; font.features: ({ "tnum": 1 }) }
    }
    EmptyState { visible: !root.audio; Layout.fillWidth: true; title: "Audio output unavailable"; detail: "Check the selected output in Devices & mic." }
    LevelSlider {
        id: volume
        objectName: "volume-slider"
        Layout.fillWidth: true
        enabled: !!root.audio
        visible: enabled
        Accessible.name: "Output volume"
        Binding { target: volume; property: "value"; value: root.audio ? root.audio.percent : 0; when: !volume.pressed && !apply.running }
        onMoved: apply.restart()
        VolumeWheel { shell: root.shell }
    }
    Timer { id: apply; interval: 80; onTriggered: if (root.audio) shell.send("volume", { percent: volume.value }) }
    RowLayout {
        Layout.fillWidth: true
        ActionButton { id: devices; text: "Devices & mic  " + Icons.forward; onClicked: shell.open("audioDevices") }
        Item { Layout.fillWidth: true }
        ActionButton { text: "Advanced settings ↗"; onClicked: { shell.send("open", { target: "audio" }); shell.close(); } }
    }
}
