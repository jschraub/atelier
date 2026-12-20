import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts

AdaptivePanel {
    id: root
    required property var shell
    property var service: shell.sharingService || null
    readonly property var state: service ? service.state : ({})
    readonly property var streams: service ? service.streams : []
    readonly property var pending: state.statusKnown === false ? null : streams.find(s => s.state === "pin_required") || null
    readonly property string pendingTarget: pending ? pending.target : ""
    readonly property string credentialKind: pending ? pending.credentialKind : ""
    property bool networkTab: false
    property bool settings: false
    readonly property bool session: streams.length > 0 || state.statusKnown === false
    readonly property bool receivers: !networkTab && !session && !!state.airplayAvailable
    readonly property string codec: ({auto: "Auto encoder", nvenc: "NVIDIA", vaapi: "AMD / Intel", none: "Software"})[state.encoder] || "Auto encoder"
    readonly property string quality: state.resolution === "max" ? "Receiver maximum" : state.resolution === "1280x720" ? "720p" : "1080p"
    onSessionChanged: if (session) { networkTab = false; settings = false; }
    onNetworkTabChanged: pinned = null
    onSettingsChanged: pinned = null
    spacing: 12
    Component.onCompleted: if (service) service.send("status")
    onPendingTargetChanged: {
        secret.text = "";
        if (pendingTarget) Qt.callLater(() => { if (root.pendingTarget) secret.forceActiveFocus(Qt.TabFocusReason); });
    }
    onCredentialKindChanged: secret.text = ""
    Component.onDestruction: secret.text = ""
    function submit() {
        const target = pendingTarget, value = secret.text;
        secret.text = "";
        if (service && !service.busy && target && value) service.respond(target, value);
    }
    function configure(encoder, resolution, audio) {
        if (service) service.configure(encoder, resolution, audio);
    }
    PanelHeader {
        title: "Screen sharing"
        ActionButton {
            objectName: "sharing-stop"
            visible: !!root.service && (!!root.state.daemonRunning || !!root.state.networkRunning || root.session)
            text: root.session || root.state.networkRunning ? "Stop sharing" : "Stop discovery"
            dangerous: true
            hint: "Stop all sharing processes started by Atelier"
            onClicked: { secret.text = ""; root.service.send("stop"); }
        }
    }
    RowLayout {
        visible: !root.session
        ActionButton {
            objectName: "sharing-airplay-tab"
            text: "AirPlay"; selected: !root.networkTab; Accessible.selected: selected
            onClicked: root.networkTab = false
        }
        ActionButton {
            objectName: "sharing-network-tab"
            text: "Miracast / Chromecast"; selected: root.networkTab; Accessible.selected: selected
            onClicked: root.networkTab = true
        }
    }
    HintText {
        visible: !root.networkTab
        color: Theme.accent
        text: "AirPlay is experimental. Avoid sharing confidential content."
    }
    HintText {
        visible: !root.networkTab && !root.session && !root.state.airplayAvailable
        text: root.service ? "Install the optional casting backend (doubletake + GStreamer plugins)" : "Sharing is disabled in this preview"
    }
    RowLayout {
        visible: root.receivers
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: "Available receivers"; font.pixelSize: Theme.sectionSize }
        ActionButton {
            objectName: "sharing-discover"
            text: root.state.daemonRunning ? "Refresh receivers" : "Find receivers"
            primary: true
            enabled: !!root.service && !!root.state.airplayAvailable && !root.service.busy
            onClicked: root.service.send("discover")
        }
    }
    Controls.ScrollView {
        id: list
        visible: root.receivers && !!root.service && root.service.devices.length > 0
        Layout.fillWidth: true; Layout.preferredHeight: Math.min(185, devices.implicitHeight)
        contentWidth: availableWidth; contentHeight: devices.implicitHeight; clip: true
        Controls.ScrollBar.vertical: ScrollHandle {}
        ColumnLayout {
            id: devices
            width: list.availableWidth
            Repeater {
                model: root.service ? root.service.devices : []
                RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Label { text: "󰤉"; color: Theme.muted; font.pixelSize: 20 }
                    Label { text: modelData.name; Layout.fillWidth: true }
                    ActionButton {
                        objectName: "sharing-device-" + modelData.target
                        text: "Connect"
                        hint: modelData.name + " · " + modelData.target
                        Accessible.name: "Connect to " + hint
                        enabled: root.receivers && !!root.service && !root.service.busy
                        onClicked: root.service.send("connect", { target: modelData.target })
                    }
                }
            }
        }
    }
    EmptyState {
        Layout.fillWidth: true; Layout.topMargin: 8; Layout.bottomMargin: 8
        visible: root.receivers && !!root.service && !root.service.devices.length
        icon: "󰤉"
        title: root.state.daemonRunning ? "No receivers found yet" : "Connect to an Apple TV"
        detail: root.state.daemonRunning ? "Check that both devices are on the same network." : "Select Find receivers to start discovery."
    }
    Rectangle { visible: root.receivers; Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
    RowLayout {
        visible: root.receivers
        Layout.fillWidth: true
        ActionButton {
            objectName: "sharing-settings"
            text: (root.settings ? Icons.expand : Icons.forward) + "  Sharing settings"
            accessibleToggle: true; selected: root.settings
            onClicked: root.settings = !root.settings
        }
        HintText {
            horizontalAlignment: Text.AlignRight
            text: root.codec + " · " + root.quality + (root.state.audio ? " · Audio on" : " · Audio off")
        }
    }
    Flow {
        visible: root.receivers && root.settings
        Layout.fillWidth: true; spacing: 6
        Repeater {
            model: [{ id: "auto", name: "Auto encoder" }, { id: "nvenc", name: "NVIDIA" },
                    { id: "vaapi", name: "AMD / Intel" }, { id: "none", name: "Software" }]
            ActionButton {
                required property var modelData
                objectName: "sharing-encoder-" + modelData.id
                text: modelData.name; selected: root.state.encoder === modelData.id
                Accessible.selected: selected
                enabled: !!root.service && !root.service.busy && root.streams.length === 0
                onClicked: root.configure(modelData.id, root.state.resolution || "1920x1080", !!root.state.audio)
            }
        }
    }
    Flow {
        visible: root.receivers && root.settings
        Layout.fillWidth: true; spacing: 6
        Repeater {
            model: [{ id: "1280x720", name: "720p" }, { id: "1920x1080", name: "1080p" }, { id: "max", name: "Receiver maximum" }]
            ActionButton {
                required property var modelData
                text: modelData.name; selected: root.state.resolution === modelData.id
                Accessible.selected: selected
                enabled: !!root.service && !root.service.busy && root.streams.length === 0
                onClicked: root.configure(root.state.encoder || "auto", modelData.id, !!root.state.audio)
            }
        }
        ActionButton {
            objectName: "sharing-audio"
            text: root.state.audio ? "Computer audio: On" : "Computer audio: Off"
            Accessible.name: "Share computer audio"; accessibleToggle: true; selected: !!root.state.audio
            enabled: !!root.service && !root.service.busy && root.streams.length === 0
            hint: "Mirrors the default output, not the microphone\nLocal playback remains on\nApplies to AirPlay only"
            onClicked: root.configure(root.state.encoder || "auto", root.state.resolution || "1920x1080", !root.state.audio)
        }
    }
    RowLayout {
        visible: root.receivers && root.settings
        ActionButton {
            objectName: "sharing-check"
            text: "Check encoders"
            enabled: !!root.service && !root.service.busy
            onClicked: root.service.send("check")
        }
        InfoButton {
            id: diagnostics
            panel: root
            Accessible.name: "Encoder diagnostics"
            detail: Object.keys(root.state.plugins || {}).length ? "GStreamer: " +
                (Object.keys(root.state.plugins).filter(key => root.state.plugins[key]).join(", ") || "No elements detected")
                + "\nPlugin availability does not confirm GPU capture." : "Check encoders to inspect GStreamer support. Capture uses the Wayland portal."
        }
    }
    HintText { visible: diagnostics.visible && diagnostics.selected; text: diagnostics.detail }
    HintText { visible: root.state.statusKnown === false; text: "Sharing status unavailable. Stop sharing before reconnecting."; color: Theme.dangerText }
    Repeater {
        model: root.streams
        Label {
            required property var modelData
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            visible: root.state.statusKnown !== false
            font.pixelSize: Theme.sectionSize
            text: modelData.name + "\u2003" + modelData.state.replace(/_/g, " ")
                + (modelData.state === "streaming" ? "\nEncoder: " + modelData.encoder + (modelData.hardware ? " (hardware)" : " (software / unknown)") : "")
            color: modelData.state === "streaming" ? Theme.good : Theme.accent
        }
    }
    ColumnLayout {
        visible: root.pendingTarget !== ""
        Layout.fillWidth: true
        Label { text: root.credentialKind === "password" ? "Receiver password" : "Enter the code shown on your TV"; color: Theme.accent }
        SearchField {
            id: secret
            objectName: "sharing-credential"
            Layout.fillWidth: true; maximumLength: 256
            echoMode: TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhHiddenText
            placeholderText: root.credentialKind === "password" ? "Receiver password" : "TV pairing code"
            onAccepted: root.submit()
        }
        ActionButton { objectName: "sharing-submit"; text: "Pair"; enabled: secret.text.length > 0 && !!root.service && !root.service.busy; onClicked: root.submit() }
    }
    HintText {
        visible: root.networkTab
        text: root.state.networkAvailable ? "Choose a receiver, pair and configure audio in Network Displays. Miracast requires Wi-Fi Direct." : "Network Displays is unavailable."
    }
    ActionButton {
        visible: root.networkTab
        objectName: "sharing-network"
        text: root.state.networkRunning ? "Network Displays is open" : "Open Network Displays ↗"
        enabled: !!root.service && !!root.state.networkAvailable && !root.service.busy && !root.state.networkRunning
        onClicked: root.service.send("network")
    }
    Label {
        visible: !!root.service && !!root.service.message
        text: root.service ? root.service.message : ""
        Layout.fillWidth: true; wrapMode: Text.WordWrap; color: Theme.muted; font.pixelSize: 12
    }
}
