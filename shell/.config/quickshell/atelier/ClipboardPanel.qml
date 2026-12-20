import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import "Focus.js" as Focus

AdaptivePanel {
    id: root
    required property var shell
    property var service: shell.clipboardService || null
    readonly property var items: service ? service.items : []
    property string selectedId: ""
    readonly property var selected: items.find(item => item.id === selectedId) || items[0] || null
    property bool previewOpen: true
    readonly property bool showPreview: previewOpen && !!selected
    spacing: 12
    function focusInitial() { search.forceActiveFocus(Qt.TabFocusReason); }
    function choose() { if (service && selected && !applySearch.running && !service.busy) service.copy(selected.id); }
    function select(index) { if (items.length) selectedId = items[Math.max(0, Math.min(items.length - 1, index))].id; }
    function move(delta) { select(list.currentIndex + delta); }
    function focusRow(index) { select(index); Qt.callLater(() => Focus.first(list.currentItem)); }
    function cycleExpiry() {
        if (!service) return;
        const options = [0, 300, 1800, 3600];
        service.setExpiry(options[(options.indexOf(service.expirySeconds || 0) + 1) % options.length]);
    }
    onItemsChanged: if (!items.some(item => item.id === selectedId)) selectedId = items.length ? items[0].id : ""
    Component.onCompleted: { if (service) service.search(""); Qt.callLater(focusInitial); }
    PanelHeader {
        title: "Clipboard"
        Label { text: "RAM only · No automatic paste"; color: Theme.muted; font.pixelSize: Theme.supportSize }
        InfoButton {
            id: privacy
            panel: root
            Accessible.name: "About clipboard history"
            detail: "Pause stops new captures. Expiry and Clear history remove remembered items without clearing the system clipboard. Enter copies the original item."
        }
    }
    HintText { visible: privacy.selected; text: privacy.detail }
    SearchField {
        id: search
        objectName: "clipboard-search"
        Layout.fillWidth: true
        placeholderText: "Search copied text or PNG images…"
        maximumLength: 512
        onTextChanged: { root.selectedId = ""; applySearch.restart(); }
        Keys.onDownPressed: root.move(1)
        Keys.onUpPressed: root.move(-1)
        onAccepted: root.choose()
    }
    Flow {
        Layout.fillWidth: true
        spacing: 8
        ActionButton {
            objectName: "clipboard-pause"
            text: root.service && root.service.paused ? "Resume history" : "Pause history"
            selected: !!root.service && root.service.paused
            accessibleToggle: true
            Accessible.name: "Pause clipboard history"
            enabled: !!root.service && (root.service.ready || !!root.service.started) && !root.service.busy
            onClicked: root.service.togglePaused()
        }
        ActionButton {
            objectName: "clipboard-expiry"
            text: "Expiry: " + ({ 0: "Off", 300: "5 min", 1800: "30 min", 3600: "1 hour" })[root.service ? root.service.expirySeconds || 0 : 0]
            Accessible.name: "Clipboard history expiry"
            hint: "Automatically remove old history\nClick to cycle Off, 5 min, 30 min, 1 hour\nDoes not clear the system clipboard"
            enabled: !!root.service && (root.service.ready || !!root.service.started) && !root.service.busy
            onClicked: root.cycleExpiry()
        }
        ActionButton {
            objectName: "clipboard-clear"
            disabledHint: root.service?.count ? "Wait for the current clipboard action." : "No history to clear."
            text: "Clear history"; dangerous: true
            hint: "Removes remembered items, not the current clipboard"
            enabled: !!root.service && (root.service.ready || !!root.service.started) && root.service.count > 0 && !root.service.busy
            onClicked: root.service.clear()
        }
    }
    Timer { id: applySearch; interval: 80; onTriggered: if (root.service) root.service.search(search.text) }
    ListView {
        id: list
        objectName: "clipboard-list"
        Layout.fillWidth: true; Layout.fillHeight: true
        Layout.preferredHeight: count ? Math.min(root.previewOpen ? 276 : 416, count * 70 - spacing) : 125
        model: root.items; spacing: 4; clip: true
        currentIndex: root.selected ? root.items.findIndex(item => item.id === root.selected.id) : -1
        boundsBehavior: Flickable.StopAtBounds
        Controls.ScrollBar.vertical: ScrollHandle {}
        onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
        delegate: Controls.AbstractButton {
            id: row
            required property var modelData
            required property int index
            objectName: "clipboard-item-" + index
            width: list.width - 8; height: 66
            hoverEnabled: true
            focusPolicy: Qt.StrongFocus
            Accessible.name: modelData.kind === "image" ? modelData.label : "Copied text: " + modelData.label
            Accessible.description: "Copy item to clipboard without pasting"
            Accessible.selected: index === list.currentIndex
            onActiveFocusChanged: if (activeFocus) root.select(index)
            onClicked: if (root.service) root.service.copy(modelData.id)
            Keys.onReturnPressed: event => { if (!event.isAutoRepeat && root.service) root.service.copy(modelData.id); }
            Keys.onEnterPressed: event => { if (!event.isAutoRepeat && root.service) root.service.copy(modelData.id); }
            onHoveredChanged: if (hovered && !list.activeFocus) root.select(index)
            Keys.onDownPressed: root.focusRow(index + 1)
            Keys.onUpPressed: root.focusRow(index - 1)
            background: Rectangle {
                radius: 8; color: row.index === list.currentIndex ? Theme.raised : "transparent"
                border.width: row.visualFocus ? 1 : 0
                border.color: Theme.accent
            }
            contentItem: RowLayout {
                spacing: 12
                Rectangle {
                    Layout.leftMargin: 10; Layout.preferredWidth: 64; Layout.preferredHeight: 44
                    radius: 5; color: Theme.background
                    Image {
                        id: thumbnail
                        anchors.fill: parent
                        visible: row.modelData.kind === "image"
                        source: row.modelData.preview || ""
                        sourceSize.width: 128; sourceSize.height: 88
                        fillMode: Image.PreserveAspectFit; asynchronous: true; cache: false
                    }
                    Label {
                        anchors.centerIn: parent; font.pixelSize: Theme.shortcutSize; font.family: Theme.mono; color: Theme.muted
                        text: row.modelData.kind === "image" ? "PNG" : "TEXT"
                        visible: row.modelData.kind !== "image" || thumbnail.status !== Image.Ready
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 5
                    Label {
                        objectName: "clipboard-summary-" + row.index
                        Layout.fillWidth: true
                        text: (row.modelData.label + (row.modelData.labelTruncated ? "…" : "")).replace(/\r?\n/g, "  ↵  ")
                        font.pixelSize: Theme.bodySize
                    }
                    Label {
                        text: row.modelData.size >= 1024 ? Math.ceil(row.modelData.size / 1024) + " KiB" : row.modelData.size + " B"
                        color: Theme.muted; font.pixelSize: Theme.supportSize
                    }
                }
                Label { text: "↵"; color: Theme.good; visible: row.index === list.currentIndex }
                ActionButton {
                    objectName: "clipboard-delete-" + row.index
                    Layout.rightMargin: 6
                    text: "×"; hint: "Remove from history"
                    Accessible.name: "Remove clipboard item from history"
                    enabled: !!root.service && !root.service.busy
                    onClicked: root.service.remove(row.modelData.id)
                }
            }
        }
        EmptyState {
            icon: "󰅌"
            anchors.centerIn: parent
            width: parent.width
            visible: list.count === 0
            title: !root.service ? "Clipboard history is unavailable in this preview"
                : !root.service.ready ? "Clipboard capture is unavailable"
                : search.text ? "No matching clipboard items"
                : root.service.paused ? "History is paused" : "No clipboard history yet"
            detail: !root.service?.ready ? "" : search.text ? "Try another search."
                : root.service.paused ? "Resume history to remember new items." : "Copy text or a PNG image to see it here."
        }
    }
    Rectangle { visible: !!root.selected; Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
    RowLayout {
        visible: !!root.selected
        Layout.fillWidth: true
        ActionButton {
            objectName: "clipboard-preview-toggle"
            text: (selected ? Icons.expand : Icons.forward) + "  Preview"
            selected: root.previewOpen; accessibleToggle: true
            onClicked: root.previewOpen = !root.previewOpen
        }
        Item { Layout.fillWidth: true }
        Label {
            text: root.items.length + " shown · " + (root.service ? root.service.count : 0) + " stored"
            color: Theme.muted; font.pixelSize: Theme.supportSize
        }
        ActionButton {
            objectName: "clipboard-copy"
            text: "Copy"; primary: true; showShortcut: true; hintShortcut: "Enter"
            enabled: !!root.service && !root.service.busy && !applySearch.running
            onClicked: root.choose()
        }
    }
    Controls.ScrollView {
        visible: root.showPreview && root.selected.kind === "text"
        Layout.fillWidth: true; Layout.preferredHeight: Math.min(120, Math.max(56, preview.implicitHeight))
        contentWidth: availableWidth
        clip: true
        Controls.ScrollBar.vertical: ScrollHandle {}
        TextEditor {
            id: preview
            activeFocusOnTab: true
            Accessible.name: "Clipboard text preview"
            text: root.showPreview && root.selected.kind === "text" ? root.selected.text : ""
            readOnly: true; selectByMouse: true; wrapMode: TextEdit.WrapAnywhere
            textFormat: TextEdit.PlainText
            color: Theme.text; font.family: Theme.mono; font.pixelSize: 12
        }
    }
    Rectangle {
        objectName: "clipboard-image-preview"
        visible: root.showPreview && root.selected.kind === "image"
        Layout.fillWidth: true; Layout.preferredHeight: 180
        radius: 8; color: Theme.background; border.color: Theme.line
        clip: true
        Image {
            id: selectedImage
            objectName: "clipboard-selected-image"
            anchors { fill: parent; margins: 8 }
            source: root.showPreview && root.selected.kind === "image" ? root.selected.preview : ""
            sourceSize.width: 1024; sourceSize.height: 768
            fillMode: Image.PreserveAspectFit; asynchronous: true; cache: false
            Accessible.name: root.selected ? root.selected.label : "Image preview"
        }
        Label {
            anchors.centerIn: parent
            visible: selectedImage.status === Image.Error || selectedImage.status === Image.Loading
            text: selectedImage.status === Image.Error ? "Preview unavailable — item may have expired" : "Loading preview…"
            color: Theme.muted; font.pixelSize: 12
        }
    }
    Label {
        objectName: "clipboard-preview-details"
        Layout.fillWidth: true; wrapMode: Text.WordWrap; font.pixelSize: 11; color: Theme.muted
        visible: root.showPreview
        text: !root.selected ? "" : root.selected.kind === "image"
            ? root.selected.width + " × " + root.selected.height + "\u00a0pixels\u2003PNG\u2003Original image is copied"
            : (root.selected.truncated ? "Showing " + root.selected.previewCharacters + " of " + root.selected.characters
                + "\u00a0characters — copying preserves the full item" : (root.selected.characters || root.selected.text.length) + "\u00a0characters\u2003Original text is copied")
    }
    Label {
        visible: !!root.service && (!!root.service.message || !root.service.ready)
        text: root.service ? root.service.message || "Capture is unavailable; existing history can still be copied." : ""
        Layout.fillWidth: true; wrapMode: Text.WordWrap; color: Theme.dangerText; font.pixelSize: Theme.supportSize
    }
    Label {
        text: "<font color='" + Theme.good + "'>↑ ↓</font> Navigate&emsp;<font color='" + Theme.good
            + "'>Enter</font> Copy&emsp;<font color='" + Theme.good
            + "'>Ctrl+Delete</font> Remove&emsp;<font color='" + Theme.good + "'>Esc</font> Close"
        textFormat: Text.RichText; font.pixelSize: 11; color: Theme.muted
    }
    Shortcut {
        sequence: "Ctrl+Delete"
        enabled: root.visible && root.shell.panel === "clipboard" && !applySearch.running
        autoRepeat: false
        onActivated: if (root.service && root.selected) root.service.remove(root.selected.id)
    }
}
