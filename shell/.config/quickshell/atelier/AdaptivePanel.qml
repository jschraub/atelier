import QtQuick
import QtQuick.Layouts

ColumnLayout {
    // MenuWindow reserves 20 px on each edge and caps the card to the output.
    readonly property int panelHeight: Math.ceil(implicitHeight) + 40
    property Item pinned: null
    spacing: 10
    function dismiss() {
        if (!pinned) return false;
        pinned = null;
        return true;
    }
}
