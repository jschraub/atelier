import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris

AdaptivePanel {
    id: root
    required property var shell
    property var service: shell.desktopServices || null
    readonly property var players: service ? service.players : []
    property var player: players.find(p => p.isPlaying) || players[0] || null
    onPlayersChanged: if (!players.includes(player)) player = players.find(p => p.isPlaying) || players[0] || null
    readonly property bool timed: !!player?.positionSupported && !!player.lengthSupported && player.length > 0
    // MPRIS estimates position on read between seek notifications.
    readonly property real elapsed: {
        clock.tick;
        return timed ? Math.max(0, Math.min(player.position, player.length)) : 0;
    }
    function duration(seconds) {
        const total = Math.floor(seconds);
        return Math.floor(total / 60) + ":" + String(total % 60).padStart(2, "0");
    }
    Timer {
        id: clock
        property int tick: 0
        running: root.visible && root.timed && root.player.isPlaying
        interval: 1000; repeat: true; triggeredOnStart: true
        onTriggered: tick++
    }
    spacing: 12
    PanelHeader {
        title: "Now playing"
        ActionButton {
            visible: !!root.player
            text: (root.player?.identity || "Player") + " ↗"
            Layout.maximumWidth: 165
            enabled: !!root.player?.canRaise
            disabledHint: "This player cannot raise its window."
            onClicked: { root.player.raise(); shell.close(); }
        }
    }
    Flow {
        visible: root.players.length > 1
        Layout.fillWidth: true
        spacing: 4
        Repeater {
            model: root.players
            ActionButton { required property var modelData; width: Math.min(implicitWidth, parent.width); text: modelData.identity; selected: modelData === root.player; Accessible.selected: selected; onClicked: root.player = modelData }
        }
    }
    EmptyState {
        icon: Icons.media
        Layout.topMargin: 12; Layout.bottomMargin: 12
        Layout.fillWidth: true; visible: !root.player
        title: root.service ? "No media players available" : "Media service unavailable"
        detail: root.service ? "Start music or video in an MPRIS-compatible app." : "Native desktop services are disabled in this preview."
    }
    RowLayout {
        visible: !!root.player
        Layout.fillWidth: true; spacing: 14
        Rectangle {
            implicitWidth: 64; implicitHeight: 64; radius: 10; color: Theme.raised
            Label { anchors.centerIn: parent; text: Icons.media; font.pixelSize: 30; color: root.player?.isPlaying ? Theme.accent : Theme.muted }
        }
        ColumnLayout {
            Layout.fillWidth: true; spacing: 4
            Label { Layout.fillWidth: true; text: root.player?.trackTitle || "Unknown track"; font.pixelSize: Theme.sectionSize; font.weight: Font.DemiBold; wrapMode: Text.Wrap; maximumLineCount: 2 }
            Label { Layout.fillWidth: true; text: root.player?.trackArtist || root.player?.identity || ""; color: Theme.muted }
            Label { Layout.fillWidth: true; visible: !!text; text: root.player?.trackAlbum || ""; color: Theme.muted; font.pixelSize: Theme.supportSize }
        }
    }
    RowLayout {
        visible: root.timed
        Layout.fillWidth: true
        Label { objectName: "media-elapsed"; text: root.duration(root.elapsed); font.pixelSize: Theme.supportSize }
        Rectangle {
            Layout.fillWidth: true; implicitHeight: 4; radius: 2; color: Theme.line
            Rectangle { height: parent.height; width: root.timed ? parent.width * root.elapsed / root.player.length : 0; radius: 2; color: Theme.accent }
        }
        Label { text: root.duration(root.player?.length || 0); font.pixelSize: Theme.supportSize; color: Theme.muted }
    }
    RowLayout {
        visible: !!root.player
        Layout.alignment: Qt.AlignHCenter
        ActionButton { text: "󰒮"; Accessible.name: "Previous track"; hint: Accessible.name; disabledHint: "Previous track unavailable."; enabled: !!root.player && root.player.canControl && root.player.canGoPrevious; onClicked: root.player.previous() }
        ActionButton { objectName: "media-toggle"; text: root.player && root.player.isPlaying ? "󰏤  Pause" : "󰐊  Play"; primary: true; enabled: !!root.player && root.player.canControl && root.player.canTogglePlaying; onClicked: root.player.togglePlaying() }
        ActionButton { text: "󰒭"; Accessible.name: "Next track"; hint: Accessible.name; disabledHint: "Next track unavailable."; enabled: !!root.player && root.player.canControl && root.player.canGoNext; onClicked: root.player.next() }
    }
}
