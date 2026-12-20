import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts

ListView {
    required property real maximumHeight
    property real minimumHeight: 0
    property real emptyHeight: minimumHeight
    // Fixed rows can be sized before the first delegate is instantiated.
    property real rowHeight: 0
    readonly property real rowsHeight: rowHeight > 0
        ? count * rowHeight + Math.max(0, count - 1) * spacing : contentHeight
    Layout.preferredHeight: count ? Math.min(maximumHeight, Math.max(minimumHeight, rowsHeight)) : emptyHeight
    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: 4
    clip: true
    Controls.ScrollBar.vertical: ScrollHandle {}
}
