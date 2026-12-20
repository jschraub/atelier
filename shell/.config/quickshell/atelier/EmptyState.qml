import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: root
    property string title: "Nothing here yet"
    property string detail: ""
    property string icon: ""
    spacing: 6
    Accessible.role: Accessible.StaticText
    Accessible.name: title + (detail ? ". " + detail : "")
    Label {
        visible: !!root.icon
        Layout.alignment: Qt.AlignHCenter
        text: root.icon
        color: Theme.muted
        font.pixelSize: 28
        Accessible.ignored: true
    }
    Label {
        text: root.title; textFormat: Text.PlainText
        color: Theme.text; font.pixelSize: Theme.bodySize; font.weight: Font.Medium
        Layout.fillWidth: true; wrapMode: Text.WordWrap; elide: Text.ElideNone
        horizontalAlignment: Text.AlignHCenter
    }
    Label {
        visible: !!root.detail; text: root.detail; textFormat: Text.PlainText
        color: Theme.muted; font.pixelSize: Theme.supportSize
        Layout.fillWidth: true; wrapMode: Text.WordWrap; elide: Text.ElideNone
        horizontalAlignment: Text.AlignHCenter
    }
}
