import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import "Focus.js" as Focus

AdaptivePanel {
    id: root
    required property var shell
    property var target: null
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
        shell.networkBusy = true;
        shell.message = "Connecting to " + row.ssid + "…";
        shell.send("connect", { ssid: row.ssid, password: secret });
        password.text = "";
        target = null;
    }
    PanelHeader {
        title: "Connectivity"
        refreshLabel: root.wifi && !root.target ? "Rescan for Wi-Fi networks" : ""
        refreshName: "network-rescan"
        busy: shell.networkBusy
        onRefreshRequested: { shell.networkBusy = true; shell.send("rescan"); }
        ActionButton {
            objectName: "wifi-toggle"
            text: !root.net ? "Wi-Fi" : root.net.wifi ? "Wi-Fi on" : "Wi-Fi off"
            selected: !!root.net && root.net.wifi
            accessibleToggle: true
            Accessible.name: "Wi-Fi"
            enabled: !shell.networkBusy && !!root.net && !root.target
            disabledHint: !root.net ? "NetworkManager unavailable." : root.target ? "Cancel password entry first." : "Network change in progress."
            onClicked: { shell.networkBusy = true; shell.send("wifi", { enabled: !root.net.wifi }); }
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
        ActionButton { text: "Advanced ↗"; onClicked: { shell.send("open", { target: "network" }); shell.close(); } }
    }
    ActionButton { visible: !root.target && !!root.net && ["portal", "limited"].includes(root.net.connectivity); text: "Sign in to this network ↗"; primary: true; onClicked: shell.send("portal") }
    HintText { visible: !root.target && root.wifi; text: shell.networkBusy ? "Working…" : "Available networks" }
    ListView {
        id: list
        visible: !root.target
        Layout.preferredHeight: count ? Math.min(244, count * 62 - spacing) : empty.implicitHeight + 20
        Layout.fillWidth: true; Layout.fillHeight: true
        model: root.net && root.net.wifi ? shell.networks.items : []
        clip: true; spacing: 4
        Controls.ScrollBar.vertical: ScrollHandle {}
        delegate: Controls.AbstractButton {
            id: row
            required property var modelData
            required property int index
            objectName: "network-" + index
            width: list.width - 8; height: 58
            hoverEnabled: true; enabled: !shell.networkBusy
            focusPolicy: Qt.StrongFocus
            Accessible.name: modelData.ssid
            Accessible.selected: !!modelData.connected
            onActiveFocusChanged: if (activeFocus) list.currentIndex = index
            Accessible.description: (modelData.connected ? "Connected" : modelData.security || "Open network") + ", signal " + modelData.signal + " percent"
            Keys.onDownPressed: Focus.row(list, index + 1)
            Keys.onUpPressed: Focus.row(list, index - 1)
            onClicked: root.connect(modelData)
            Keys.onReturnPressed: event => { if (!event.isAutoRepeat) root.connect(modelData); }
            Keys.onEnterPressed: event => { if (!event.isAutoRepeat) root.connect(modelData); }
            background: Rectangle {
                radius: 8; color: row.hovered || row.visualFocus || row.modelData.connected ? Theme.raised : "transparent"
                border.width: row.visualFocus ? 1 : 0; border.color: Theme.accent
            }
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
        onClicked: { shell.send("vpn"); shell.close(); }
    }
    Repeater {
        model: shell.networks.proton ? [] : shell.networks.vpns
        ActionButton {
            required property var modelData
            visible: !root.target; alignLeft: true
            Layout.fillWidth: true; text: "󰒃  " + modelData.name + (root.net && root.net.vpn === modelData.name ? "\u2003Disconnect" : "\u2003Connect")
            enabled: !shell.networkBusy
            onClicked: { shell.networkBusy = true; shell.send("vpn", { uuid: modelData.uuid }); }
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
