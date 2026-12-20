import QtQuick
import Quickshell
import "." as Atelier
import "Focus.js" as Focus

FloatingWindow {
    id: window
    required property var shell
    implicitWidth: shell.panel === "power" ? 460 : shell.panel === "clipboard" ? 680 : 620
    implicitHeight: page.item ? page.item.panelHeight : 100
    Component { id: sharing; Atelier.SharingPanel { shell: window.shell } }
    Component { id: power; Atelier.PowerPanel { shell: window.shell } }
    Component { id: clipboard; Atelier.ClipboardPanel { shell: window.shell } }
    Loader {
        id: page
        anchors { fill: parent; margins: 20 }
        sourceComponent: ({ sharing, power, clipboard })[window.shell.panel] || null
        onLoaded: Qt.callLater(() => {
            if (item?.focusInitial) item.focusInitial();
            else if (item) Focus.first(item);
        })
    }
    Shortcut { sequence: "Escape"; onActivated: if (!page.item?.dismiss()) window.shell.close() }
}
