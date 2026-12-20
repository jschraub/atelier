import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: bar
    required property var shell
    anchors { left: true; right: true; top: !shell.preview; bottom: shell.preview }
    implicitHeight: Theme.barHeight
    exclusiveZone: shell.preview ? 0 : Theme.barHeight
    color: Theme.background
    WlrLayershell.namespace: "atelier-bar"
    BarContent { anchors.fill: parent; shell: bar.shell; screen: bar.screen }
}
