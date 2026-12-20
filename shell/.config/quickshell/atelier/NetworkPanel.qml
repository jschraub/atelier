import QtQuick
import QtQuick.Layouts
import "Focus.js" as Focus

AdaptivePanel {
    id: root
    required property var shell
    property var target: null
    property string connecting: ""
    readonly property string progress: shell.networkBusy && connecting ? "Connecting to " + connecting + "…" : ""
    Connections {
        target: root.shell
        function onNetworkBusyChanged() { if (!root.shell.networkBusy) root.connecting = ""; }
    }
    property var net: shell.state.network
    property var bluetooth: shell.state.bluetooth
    readonly property bool wifi: !!net?.wifi
    onWifiChanged: if (!wifi && target) dismiss()
    function dismiss() {
        if (target) {
            password.text = "";
            target = null;
            Qt.callLater(() => Focus.first(list.currentItem));
            return true;
        }
        if (!pinned) return false;
        pinned = null;
        return true;
    }
    function connect(row) {
        if (!wifi || row.connected || shell.networkBusy || target) return;
        if (row.security && !row.uuid) {
            password.text = "";
            list.currentIndex = shell.networks.items.findIndex(item => item.ssid === row.ssid);
            target = row;
            password.forceActiveFocus(Qt.TabFocusReason);
        }
        else submit(row, "");
    }
    function submit(row, secret) {
        if (!wifi || shell.networkBusy || !row) return;
        if (!shell.send("connect", { ssid: row.ssid, password: secret })) return;
        connecting = row.ssid;
        password.text = "";
        target = null;
    }
    PanelHeader {
        title: "Connectivity"
        refreshLabel: root.wifi && !root.target ? "Rescan for Wi-Fi networks" : ""
        refreshName: "network-rescan"
        busy: shell.networkBusy
        onRefreshRequested: shell.send("rescan")
        ActionButton {
            objectName: "wifi-toggle"
            text: !root.net ? "Wi-Fi" : root.net.wifi ? "Wi-Fi on" : "Wi-Fi off"
            selected: !!root.net && root.net.wifi
            accessibleToggle: true
            Accessible.name: "Wi-Fi"
            enabled: !shell.networkBusy && !!root.net && !root.target
            disabledHint: !root.net ? "NetworkManager unavailable." : root.target ? "Cancel password entry first." : "Network change in progress."
            onClicked: shell.send("wifi", { enabled: !root.net.wifi })
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !root.target
        ColumnLayout {
            Layout.fillWidth: true; spacing: 3
            Label { Layout.fillWidth: true; text: root.net?.label || "Network unavailable"; font.pixelSize: Theme.sectionSize; font.weight: Font.Medium }
            Label { visible: !!text; Layout.fillWidth: true; text: root.net?.address || ""; font.family: Theme.mono; font.pixelSize: Theme.supportSize; color: Theme.muted }
        }
        Label { visible: !!root.net?.vpn; text: "󰒃 VPN"; color: Theme.good }
        ActionButton { text: "Advanced ↗"; onClicked: if (shell.send("open", { target: "network" })) shell.close() }
    }
    ActionButton { visible: !root.target && !!root.net && ["portal", "limited"].includes(root.net.connectivity); text: "Sign in to this network ↗"; primary: true; onClicked: shell.send("portal") }
    HintText { visible: !root.target && root.wifi; text: shell.networkBusy ? "Working…" : "Available networks" }
    PanelList {
        id: list
        visible: !root.target
        rowHeight: 58; maximumHeight: 244; emptyHeight: empty.implicitHeight + 20
        model: root.net && root.net.wifi ? shell.networks.items : []
        delegate: PanelRow {
            id: row
            objectName: "network-" + index
            enabled: !shell.networkBusy
            Accessible.name: modelData.ssid
            selected: !!modelData.connected
            highlighted: hovered || visualFocus || selected
            onActiveFocusChanged: if (activeFocus) list.currentIndex = index
            Accessible.description: (modelData.connected ? "Connected" : modelData.security || "Open network") + ", signal " + modelData.signal + " percent"
            onClicked: root.connect(modelData)
            contentItem: RowLayout {
                spacing: 12
                Label { Layout.leftMargin: 10; text: row.modelData.signal >= 75 ? "󰤨" : row.modelData.signal >= 50 ? "󰤥" : row.modelData.signal >= 25 ? "󰤢" : "󰤟"; font.pixelSize: 20; color: row.modelData.connected ? Theme.good : Theme.muted }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 3
                    Label { text: row.modelData.ssid; Layout.fillWidth: true }
                    Label {
                        Layout.fillWidth: true
                        text: (row.modelData.connected ? "Connected" : row.modelData.uuid ? "Saved" : "")
                            + (row.modelData.connected || row.modelData.uuid ? " · " : "") + (row.modelData.security || "Open network")
                        color: row.modelData.connected ? Theme.good : Theme.muted; font.pixelSize: Theme.supportSize
                    }
                }
                Label { text: row.modelData.signal + "%"; color: Theme.muted; font.pixelSize: 12; Layout.rightMargin: 10 }
            }
        }
        EmptyState {
            id: empty
            anchors.centerIn: parent; width: parent.width; visible: list.count === 0
            title: !root.net ? "NetworkManager unavailable" : !root.net.wifi ? "Wi-Fi is turned off" : "No cached networks"
            detail: !root.net ? "Open Desktop health to inspect the session." : !root.net.wifi
                ? "Turn Wi-Fi on when ready to connect." : "Press Alt+R to rescan. Nothing connects automatically."
        }
    }
    ColumnLayout {
        visible: root.target !== null
        Layout.fillWidth: true; spacing: 8
        Label { Layout.fillWidth: true; text: root.target ? "Password for " + root.target.ssid : ""; color: Theme.accent }
        SearchField {
            id: password; objectName: "wifi-password"
            Layout.fillWidth: true; echoMode: TextInput.Password
            inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
            placeholderText: "Wi-Fi password"
            onAccepted: if (root.target && text.length) root.submit(root.target, text)
        }
        RowLayout {
            ActionButton { text: "Cancel"; onClicked: root.dismiss() }
            ActionButton { text: "Connect"; primary: true; enabled: password.text.length > 0; disabledHint: "Enter the network password first."; onClicked: root.submit(root.target, password.text) }
        }
    }
    Rectangle { visible: !root.target; Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
    ActionButton {
        objectName: "proton-vpn-action"
        visible: !root.target && shell.networks.proton
        alignLeft: true
        Layout.fillWidth: true
        text: root.net && root.net.vpn ? "󰒃  " + root.net.vpn + "\u2003Manage in Proton ↗" : "󰒃  Open Proton VPN ↗"
        enabled: !shell.networkBusy
        onClicked: if (shell.send("vpn")) shell.close()
    }
    Repeater {
        model: shell.networks.proton ? [] : shell.networks.vpns
        ActionButton {
            required property var modelData
            visible: !root.target; alignLeft: true
            Layout.fillWidth: true; text: "󰒃  " + modelData.name + (root.net && root.net.vpn === modelData.name ? "\u2003Disconnect" : "\u2003Connect")
            enabled: !shell.networkBusy
            onClicked: shell.send("vpn", { uuid: modelData.uuid })
        }
    }
    ActionButton {
        objectName: "bluetooth-action"
        visible: !root.target; alignLeft: true
        Layout.fillWidth: true
        text: "󰂯  Bluetooth" + (!root.bluetooth ? "\u2003Unavailable" : root.bluetooth.connected.length
            ? "\u2003" + root.bluetooth.connected.length + " connected" : root.bluetooth.powered ? "\u2003On" : "\u2003Off") + "  " + Icons.forward
        hint: root.bluetooth && root.bluetooth.connected.length ? root.bluetooth.connected.join("\n")
            : root.bluetooth && root.bluetooth.powered ? "Bluetooth on\nNo connected devices" : "Bluetooth off"
        onClicked: shell.open("bluetooth")
    }
    ActionButton {
        objectName: "cast-action"
        visible: !root.target; alignLeft: true
        Layout.fillWidth: true
        text: "󰤉  Screen sharing  " + Icons.forward
        hint: "AirPlay, Miracast and Chromecast"
        hintShortcut: "Super+Ctrl+S"
        onClicked: shell.open("sharing")
    }
}
