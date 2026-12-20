import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root
    required property string kind
    required property int percent
    required property bool muted
    readonly property bool silent: kind !== "brightness" && muted
    readonly property string caption: kind === "brightness" ? "Brightness" : kind === "microphone" ? "Microphone" : "Volume"
    color: Theme.panel; radius: Theme.radius; border.color: Theme.line
    Accessible.role: Accessible.Indicator
    Accessible.name: caption + (silent ? " muted" : " " + percent + "%")
    ColumnLayout {
        anchors { fill: parent; margins: 16 }
        spacing: 10
        RowLayout {
            spacing: 10
            Label {
                text: root.kind === "brightness" ? "󰃠" : root.kind === "microphone" ? (root.silent ? "󰍭" : "󰍬") : root.silent ? "󰝟" : "󰕾"
                font.pixelSize: Theme.titleSize; color: root.silent ? Theme.muted : Theme.accent
                Accessible.ignored: true
            }
            Label { text: root.caption; Layout.fillWidth: true; font.weight: Font.Medium }
            Label {
                objectName: "osd-value"
                text: root.silent ? "Muted" : root.percent + "%"
                font.pixelSize: root.silent ? Theme.sectionSize : Theme.metricSize
                font.weight: Font.DemiBold; font.features: ({ "tnum": 1 })
                color: root.silent ? Theme.muted : Theme.text
            }
        }
        Rectangle {
            Layout.fillWidth: true; implicitHeight: 6; radius: 3; color: Theme.line
            Rectangle {
                objectName: "osd-fill"
                width: parent.width * root.percent / 100; height: parent.height; radius: parent.radius
                color: root.silent ? Theme.muted : Theme.accent
            }
        }
    }
}
