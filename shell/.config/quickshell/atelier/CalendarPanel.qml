import QtQuick
import QtQuick.Layouts

AdaptivePanel {
    id: root
    spacing: 12
    property date today: new Date()
    property date month: new Date(today.getFullYear(), today.getMonth(), 1)
    property date selected: today
    function focusInitial() { focusDate(selected); }
    function focusDate(date) {
        root.selected = date;
        if (month.getMonth() !== date.getMonth() || month.getFullYear() !== date.getFullYear())
            root.month = new Date(date.getFullYear(), date.getMonth(), 1);
        Qt.callLater(function() {
            for (let i = 0; i < dates.count; i++) {
                const button = dates.itemAt(i);
                if (button && button.modelData.toDateString() === date.toDateString()) {
                    button.forceActiveFocus(Qt.TabFocusReason); break;
                }
            }
        });
    }
    function moveDate(date, offset) { focusDate(new Date(date.getFullYear(), date.getMonth(), date.getDate() + offset)); }
    function changeMonth(delta, focusDay) {
        const last = new Date(month.getFullYear(), month.getMonth() + delta + 1, 0);
        const next = new Date(last.getFullYear(), last.getMonth(), Math.min(selected.getDate(), last.getDate()));
        if (focusDay) focusDate(next);
        else { selected = next; month = new Date(next.getFullYear(), next.getMonth(), 1); }
    }
    Shortcut { sequence: "PgUp"; onActivated: root.changeMonth(-1, true) }
    Shortcut { sequence: "PgDown"; onActivated: root.changeMonth(1, true) }
    property var days: {
        const offset = (month.getDay() + 6) % 7;
        const length = new Date(month.getFullYear(), month.getMonth() + 1, 0).getDate();
        return Array.from({ length: Math.ceil((offset + length) / 7) * 7 }, (_, i) => new Date(month.getFullYear(), month.getMonth(), i - offset + 1));
    }
    PanelHeader {
        title: Qt.formatDate(root.month, "MMMM yyyy")
        ActionButton { text: Icons.back; Accessible.name: "Previous month"; hint: Accessible.name; hintShortcut: "PgUp"; onClicked: root.changeMonth(-1, false) }
        ActionButton { text: Icons.forward; Accessible.name: "Next month"; hint: Accessible.name; hintShortcut: "PgDown"; onClicked: root.changeMonth(1, false) }
    }
    GridLayout {
        Layout.fillWidth: true; Layout.fillHeight: true
        columns: 7; uniformCellWidths: true; columnSpacing: 2; rowSpacing: 3
        Repeater {
            model: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
            Label { required property var modelData; text: modelData; color: Theme.muted; font.pixelSize: Theme.supportSize; horizontalAlignment: Text.AlignHCenter; Layout.fillWidth: true }
        }
        Repeater {
            id: dates
            model: root.days
            ActionButton {
                required property var modelData
                objectName: "calendar-date-" + Qt.formatDate(modelData, "yyyy-MM-dd")
                Layout.fillWidth: true; Layout.fillHeight: true
                horizontalPadding: 3
                tabularDigits: true
                text: modelData.getDate()
                selected: modelData.toDateString() === root.selected.toDateString()
                // Keep adjacent-month dates readable; distinguish them without
                // compositing the whole control below text contrast thresholds.
                textColor: modelData.getMonth() === root.month.getMonth() ? Theme.text : Theme.muted
                Accessible.name: Qt.formatDate(modelData, "dddd, d MMMM yyyy")
                Accessible.selected: selected
                hint: Qt.formatDate(modelData, "dddd, d MMMM yyyy")
                onClicked: root.focusDate(modelData)
                Keys.onLeftPressed: root.moveDate(modelData, -1)
                Keys.onRightPressed: root.moveDate(modelData, 1)
                Keys.onUpPressed: root.moveDate(modelData, -7)
                Keys.onDownPressed: root.moveDate(modelData, 7)
                Rectangle { anchors { bottom: parent.bottom; bottomMargin: 2; horizontalCenter: parent.horizontalCenter } width: 3; height: 3; radius: 2; color: Theme.accent; visible: modelData.toDateString() === root.today.toDateString() }
            }
        }
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
    RowLayout {
        Label { Layout.fillWidth: true; text: Qt.formatDate(root.selected, "dddd, d MMMM yyyy"); color: Theme.muted; font.pixelSize: Theme.secondarySize }
        ActionButton { text: "Today"; primary: true; onClicked: { root.today = new Date(); root.focusDate(root.today); } }
    }
}
