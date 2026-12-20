import QtQuick
import QtQuick.Layouts
import Quickshell

Item {
    id: bar
    required property var shell
    required property var screen
    readonly property bool narrow: width < 960
    readonly property int inset: narrow ? 5 : 12
    implicitHeight: Theme.barHeight
    property var monitor: (shell.state.monitors || []).find(m => m.name === screen.name) || ({})
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
    RowLayout {
        id: left
        anchors { left: parent.left; leftMargin: bar.inset; verticalCenter: parent.verticalCenter }
        spacing: bar.narrow ? 3 : 10
        ActionButton {
            id: applicationsButton
            objectName: "applications-control"
            horizontalPadding: bar.narrow ? 6 : 12
            text: shell.preview ? "Atelier\u2003Preview" : "Applications"
            Accessible.name: "Applications"
            selected: shell.panel === "launcher"
            hint: "Applications"
            hintShortcut: "Super+Space"
            onClicked: shell.open("launcher", bar.screen)
            contentItem: Item {
                id: applicationsContent
                readonly property rect iconInk: iconMetrics.tightBoundingRect
                readonly property rect captionInk: captionMetrics.tightBoundingRect
                implicitWidth: iconInk.width + (bar.narrow ? 0 : 8 + captionInk.width)
                implicitHeight: Math.max(applicationsIcon.implicitHeight, applicationsCaption.implicitHeight)
                TextMetrics { id: iconMetrics; text: applicationsIcon.text; font: applicationsIcon.font }
                TextMetrics { id: captionMetrics; text: applicationsCaption.text; font: applicationsCaption.font }
                // Separate fallback-glyph and text baselines: equal line-box
                // alignment otherwise puts the grid icon below the caption.
                Label {
                    id: applicationsIcon
                    objectName: "applications-icon"
                    text: "▦"
                    x: -applicationsContent.iconInk.x
                    y: (parent.height - applicationsContent.iconInk.height) / 2 - baselineOffset - applicationsContent.iconInk.y
                    width: Math.max(implicitWidth, applicationsContent.iconInk.width)
                    height: implicitHeight
                    verticalAlignment: Text.AlignTop
                    color: applicationsButton.selected ? Theme.accent : applicationsButton.textColor
                    Accessible.ignored: true
                }
                Label {
                    id: applicationsCaption
                    objectName: "applications-caption"
                    visible: !bar.narrow
                    text: applicationsButton.text
                    x: applicationsContent.iconInk.width + 8 - applicationsContent.captionInk.x
                    y: (parent.height - applicationsContent.captionInk.height) / 2 - baselineOffset - applicationsContent.captionInk.y
                    width: Math.max(implicitWidth, applicationsContent.captionInk.width)
                    height: implicitHeight
                    verticalAlignment: Text.AlignTop
                    color: applicationsButton.selected ? Theme.accent : applicationsButton.textColor
                    Accessible.ignored: true
                }
            }
        }
        ActionButton {
            objectName: "ai-control"
            horizontalPadding: bar.narrow ? 6 : Theme.barButtonPadding
            text: "󰧑"
            Accessible.name: "AI Ask and Work"
            selected: shell.panel === "ai"
            hint: "Open AI Ask and Work. No prompt is submitted."
            onClicked: shell.open("ai", bar.screen)
        }
        Rectangle { width: 1; height: 16; color: Theme.line }
    }
    Flickable {
        id: strip
        objectName: "workspace-strip"
        anchors { left: left.right; leftMargin: left.spacing; verticalCenter: parent.verticalCenter }
        width: Math.max(0, Math.min(contentWidth, right.x - x - bar.inset))
        height: 28
        contentWidth: spaces.implicitWidth
        contentHeight: height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        function reveal(button) {
            if (!button) return;
            if (button.x < contentX) contentX = button.x;
            else if (button.x + button.width > contentX + width) contentX = button.x + button.width - width;
            contentX = Math.max(0, Math.min(contentX, contentWidth - width));
        }
        function revealActive() {
            for (let i = 0; i < buttons.count; i++) {
                const button = buttons.itemAt(i);
                if (button?.selected) { reveal(button); break; }
            }
        }
        onWidthChanged: Qt.callLater(revealActive)
        onContentWidthChanged: Qt.callLater(revealActive)
        WheelHandler {
            enabled: strip.contentWidth > strip.width
            onWheel: event => {
                strip.contentX = Math.max(0, Math.min(strip.contentWidth - strip.width,
                    strip.contentX - (event.pixelDelta.y || event.angleDelta.y / 120 * 62)));
                event.accepted = true;
            }
        }
        Row {
            id: spaces
            spacing: 3
            Repeater {
                id: buttons
                onItemAdded: Qt.callLater(strip.revealActive)
                // Keep delegates and scroll position across unrelated state updates.
                readonly property string workspaceIds: {
                    const occupied = (shell.state.workspaces || []).filter(w => w.id > 0 && w.monitor === bar.screen.name).map(w => w.id);
                    const current = bar.monitor.activeWorkspace ? bar.monitor.activeWorkspace.id : 1;
                    return Array.from(new Set([1, 2, 3, 4, 5].concat(occupied, [current]))).sort((a, b) => a - b).join(",");
                }
                model: workspaceIds.split(",").map(Number)
                ActionButton {
                    id: workspaceButton
                    required property var modelData
                    readonly property var workspace: (shell.state.workspaces || []).find(
                        w => w.id === modelData && w.monitor === bar.screen.name)
                    readonly property int windowCount: workspace ? (workspace.windows || 0) : 0
                    objectName: "workspace-" + modelData
                    horizontalPadding: 4
                    implicitWidth: Math.max(28, contentItem.implicitWidth + horizontalPadding * 2)
                    implicitHeight: 28
                    selected: !!bar.monitor.activeWorkspace && bar.monitor.activeWorkspace.id === modelData
                    onSelectedChanged: if (selected) Qt.callLater(strip.revealActive)
                    onVisualFocusChanged: if (visualFocus) strip.reveal(this)
                    textColor: windowCount > 0 ? Theme.accent : Theme.muted
                    text: String(modelData)
                    Accessible.name: "Workspace " + modelData
                    Accessible.selected: selected
                    hint: "Workspace\u00a0" + modelData + "\n" + (windowCount === 0 ? "Empty"
                        : windowCount + (windowCount === 1 ? "\u00a0window" : "\u00a0windows"))
                    background: Rectangle {
                        radius: 7
                        color: workspaceButton.down ? Theme.hover
                            : workspaceButton.selected || workspaceButton.hovered || workspaceButton.visualFocus ? Theme.raised : "transparent"
                        border.width: workspaceButton.visualFocus ? 1 : 0
                        border.color: Theme.accent
                        Rectangle {
                            anchors { bottom: parent.bottom; bottomMargin: 2; horizontalCenter: parent.horizontalCenter }
                            visible: workspaceButton.selected
                            width: 12; height: 2; radius: 1; color: Theme.accent
                        }
                    }
                    onClicked: shell.send("workspace", { number: modelData })
                }
            }
        }
    }
    Label {
        objectName: "window-title"
        anchors { left: strip.right; leftMargin: 16; verticalCenter: parent.verticalCenter }
        width: Math.max(0, right.x - x - 16)
        visible: width >= 100
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: 12
        color: Theme.muted
        text: shell.state.window ? (shell.state.window.title || "Atelier") : "Connecting…"
    }
    BarControls {
        id: right
        objectName: "bar-controls"
        anchors { right: parent.right; rightMargin: bar.inset; verticalCenter: parent.verticalCenter }
        shell: bar.shell
        output: bar.screen
        compact: bar.width < 1400
        narrow: bar.narrow
        dateTime: clock.date
    }
    SystemClock { id: clock; precision: SystemClock.Minutes }
}
