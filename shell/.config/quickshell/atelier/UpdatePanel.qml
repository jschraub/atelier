import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts

Item {
    id: root
    required property var shell
    readonly property var service: shell.updateService
    readonly property var status: service.status || {}
    readonly property var remote: status.remote || {}
    readonly property var atelierRemote: status.atelier_remote || {}
    readonly property bool incoming: remote.behind > 0 || atelierRemote.behind > 0
    readonly property var setup: service.available ? service.setupAudit || {} : {}
    readonly property var counts: setup.counts || {}
    readonly property string machine: setup.machine || status.machine || ""
    readonly property bool idle: service.started && service.available && !service.busy
    readonly property bool updating: service.terminalOpen || !!status.update_active
    readonly property bool needsDeployment: incoming || status.verified_current_checkout === false
        || !!status.authentication_refresh_required || (status.missing_dependencies || []).length > 0
        || (!!setup.matrix_update && setup.matrix_update.state === "DRIFT")
    readonly property bool needsSetup: !!counts.DRIFT || (setup.retired_installed || []).length > 0
        || (setup.manual || []).length > 0 || (setup.repair_items || []).length > 0
    readonly property bool detailsVisible: detailsButton.expanded
    property bool waitingForFocus: true
    readonly property int panelHeight: Math.ceil(layout.implicitHeight) + 40
    readonly property string unavailable: updating ? "Finish the active review or update first."
        : service.busy ? "Wait for the current check." : !idle ? "Refresh to reconnect."
        : (status.blockers || [])[0] || "See Details for requirements."
    // MenuWindow supplies the height. Audit rows must never set the outer
    // panel's minimum height or push its actions outside the clipped card.
    implicitHeight: 0

    function revision(value) { return value ? value.slice(0, 12) : "Unknown"; }
    function focusInitial() {
        if (checkButton.enabled) { checkButton.forceActiveFocus(Qt.TabFocusReason); waitingForFocus = false; }
        else if (header.refreshButton.enabled) { header.refreshButton.forceActiveFocus(Qt.TabFocusReason); waitingForFocus = false; }
        else detailsButton.forceActiveFocus(Qt.TabFocusReason);
    }
    onDetailsVisibleChanged: {
        waitingForFocus = false;
        if (!detailsVisible && scroll.contentItem) scroll.contentItem.contentY = 0;
    }
    Shortcut { sequence: "Alt+C"; enabled: checkButton.enabled; autoRepeat: false; onActivated: service.check() }
    Shortcut { sequence: "Alt+U"; enabled: updateButton.visible && updateButton.enabled; autoRepeat: false; onActivated: service.update() }
    Shortcut { sequence: "Alt+S"; enabled: applyButton.visible && applyButton.enabled; autoRepeat: false; onActivated: service.applySetup() }
    Shortcut { sequence: "Alt+M"; enabled: root.detailsVisible && root.idle && !root.updating; autoRepeat: false; onActivated: service.configureSetup() }

    ColumnLayout {
        id: layout
        anchors.fill: parent
        spacing: 12
        PanelHeader {
            id: header
            title: "Desktop updates"
            refreshName: "updates-refresh"
            refreshLabel: "Refresh cached status and audit local setup without checking online"
            busy: service.busy
            onBusyChanged: if (!busy && root.waitingForFocus) Qt.callLater(root.focusInitial)
            onRefreshRequested: service.refresh()
            Label {
                id: machineLabel
                text: root.machine
                visible: !!text && header.width >= 568 && implicitWidth <= 160
                color: Theme.muted; font.pixelSize: Theme.supportSize
            }
            DetailsButton {
                id: detailsButton
                objectName: "updates-details-toggle"
                label: "Details"
                Accessible.name: root.detailsVisible ? "Hide update details" : "Show update details"
                hint: "Revisions, component checks and diagnostic details"
                hintShortcut: "Alt+I"
            }
        }
        Controls.ScrollView {
            id: scroll
            objectName: "updates-scroll"
            Layout.fillWidth: true; Layout.fillHeight: true
            Layout.minimumHeight: 0
            Layout.preferredHeight: Math.min(root.detailsVisible ? 500 : 315, body.implicitHeight)
            contentWidth: availableWidth
            contentHeight: body.implicitHeight
            clip: true
            Controls.ScrollBar.vertical: ScrollHandle {}
            ColumnLayout {
                id: body
                width: scroll.availableWidth
                HintText {
                    visible: !!root.machine && !machineLabel.visible
                    text: root.machine; font.pixelSize: Theme.supportSize
                }
                spacing: 10
                GridLayout {
                    Layout.fillWidth: true
                    columns: scroll.availableWidth >= 540 ? 2 : 1
                    uniformCellWidths: true
                    columnSpacing: 18; rowSpacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                        Label { text: "Updates"; color: Theme.muted; font.pixelSize: Theme.secondarySize }
                        HintText {
                            objectName: "updates-summary"
                            text: !service.available ? (service.busy ? "Reading update status…" : "Update status unavailable")
                                : root.updating ? "Review terminal or update is active"
                                : root.incoming ? "Update available (cached)"
                                : root.needsDeployment ? "Desktop changes need review"
                                : root.remote.revision ? "No incoming updates (cached)" : "No cached update information"
                            font.pixelSize: Theme.sectionSize; font.weight: Font.Medium
                            color: root.updating || root.needsDeployment ? Theme.accent : Theme.text
                        }
                        HintText {
                            visible: service.available && !root.updating
                            text: service.checkedAt ? "Checked online this session." : "Check online for the latest revision."
                            font.pixelSize: Theme.supportSize
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                        Label { text: "Local setup"; color: Theme.muted; font.pixelSize: Theme.secondarySize }
                        HintText {
                            objectName: "updates-setup-summary"
                            text: !root.setup.available ? (service.busy ? "Checking installed setup…" : "Setup audit unavailable")
                                : root.counts.DRIFT ? root.counts.DRIFT + " setup issue" + (root.counts.DRIFT === 1 ? "" : "s")
                                : "No configuration drift"
                            font.pixelSize: Theme.sectionSize; font.weight: Font.Medium
                            color: root.counts.DRIFT ? Theme.dangerText : root.setup.available && !root.counts.UNKNOWN ? Theme.good : Theme.text
                        }
                        HintText {
                            visible: !!root.setup.available && !!root.counts.UNKNOWN
                            text: root.counts.UNKNOWN + (root.counts.UNKNOWN === 1 ? " check" : " checks") + " unverified · See Details"
                            font.pixelSize: Theme.supportSize
                        }
                    }
                }
                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
                Label {
                    visible: !root.setup.available && !!root.setup.error
                    text: root.setup.error || ""
                    color: Theme.dangerText; font.pixelSize: 12
                    Layout.fillWidth: true; wrapMode: Text.Wrap; elide: Text.ElideNone
                }
                Label {
                    visible: (root.status.blockers || []).length > 0
                    text: "Update blocked: " + ((root.status.blockers || [])[0] || "")
                        + ((root.status.blockers || []).length > 1 ? "\nMore blockers in Details." : "")
                    color: Theme.dangerText
                    Layout.fillWidth: true; wrapMode: Text.Wrap; elide: Text.ElideNone
                }
                Label {
                    visible: !!root.setup.apply_blocker
                    text: root.setup.apply_blocker || ""
                    color: Theme.dangerText
                    Layout.fillWidth: true; wrapMode: Text.Wrap; elide: Text.ElideNone
                }
                Label {
                    visible: (root.status.missing_dependencies || []).length > 0 || !!root.status.authentication_refresh_required
                    text: "Packages or authentication files need separate approval."
                    color: Theme.accent
                    Layout.fillWidth: true; wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
                Label {
                    visible: (root.setup.retired_installed || []).length > 0
                    text: (root.setup.retired_installed || []).length + " retired packages need review. Nothing is removed automatically."
                    color: Theme.accent
                    Layout.fillWidth: true; wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
                Label {
                    visible: !!root.setup.matrix_update && root.setup.matrix_update.state === "DRIFT"
                    text: "Matrix Studio update available"
                    color: Theme.accent; Layout.fillWidth: true
                }
                Label {
                    objectName: "updates-message"
                    visible: !!service.message; text: service.message
                    Accessible.role: Accessible.AlertMessage
                    Layout.fillWidth: true; wrapMode: Text.Wrap; elide: Text.ElideNone
                }
                Loader {
                    active: root.detailsVisible
                    visible: active
                    Layout.fillWidth: true
                    sourceComponent: ColumnLayout {
                        spacing: 12
                        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.line }
                        Label { text: "Revisions"; font.pixelSize: Theme.sectionSize; font.weight: Font.Medium }
                        DetailRow { label: "Checkout revision"; value: root.revision(root.status.checkout_revision) }
                        DetailRow {
                            label: "Last updater verification"
                            value: root.status.last_verified_revision ? root.revision(root.status.last_verified_revision)
                                : root.status.last_verified_checked ? "Not yet recorded" : "Unavailable"
                        }
                        DetailRow { label: "Cached origin/main"; value: root.revision(root.remote.revision) }
                        DetailRow {
                            visible: !!root.status.atelier_revision
                            label: "Atelier checkout"; value: root.revision(root.status.atelier_revision)
                        }
                        DetailRow {
                            visible: !!root.status.atelier_revision
                            label: "Last verified Atelier"
                            value: root.status.atelier_last_verified_revision ? root.revision(root.status.atelier_last_verified_revision)
                                : root.status.last_verified_checked ? "Not yet recorded" : "Unavailable"
                        }
                        DetailRow {
                            visible: !!root.atelierRemote.revision
                            label: "Atelier cached origin/main"; value: root.revision(root.atelierRemote.revision)
                        }
                        Label {
                            text: service.checkedAt ? "Last successful network check in this panel: " + service.checkedAt
                                : "No network check performed in this panel."
                            color: Theme.muted; font.pixelSize: 12
                            Layout.fillWidth: true; wrapMode: Text.WordWrap; elide: Text.ElideNone
                        }
                        Label { text: "Setup checks"; font.pixelSize: Theme.sectionSize; font.weight: Font.Medium }
                        Label {
                            text: (root.counts.OK || 0) + " matching checks · " + (root.counts.DRIFT || 0) + " drift · "
                                + (root.counts.UNKNOWN || 0) + " unverified"
                                + (root.setup.checked_at ? "\nAudit completed: " + root.setup.checked_at : "")
                                + "\nInstalled state is checked against this checkout, not completion receipts."
                            color: Theme.muted; font.pixelSize: 12
                            Layout.fillWidth: true; wrapMode: Text.WordWrap; elide: Text.ElideNone
                        }
                        Repeater {
                            model: root.setup.components || []
                            RowLayout {
                                id: componentRow
                                required property var modelData
                                Layout.fillWidth: true
                                Label { text: componentRow.modelData.id; Layout.fillWidth: true }
                                Label {
                                    text: componentRow.modelData.mode === "preserve" ? "Preserve selection" : componentRow.modelData.required ? "Required" : "Not selected"
                                    color: Theme.muted; font.pixelSize: 12
                                }
                                StatusBadge { statusCode: componentRow.modelData.state }
                            }
                        }
                        Label {
                            visible: !!root.setup.matrix_update
                            text: "Matrix Studio\n" + ((root.setup.matrix_update || {}).detail || "")
                            color: Theme.muted; font.pixelSize: 12
                            Layout.fillWidth: true; wrapMode: Text.Wrap; elide: Text.ElideNone
                        }
                        Label {
                            visible: (root.status.blockers || []).length > 1
                            text: (root.status.blockers || []).join("\n")
                            color: Theme.dangerText
                            Layout.fillWidth: true; wrapMode: Text.Wrap; elide: Text.ElideNone
                        }
                        Repeater {
                            model: (root.setup.findings || []).filter(f => f.state !== "OK")
                            Label {
                                required property var modelData
                                text: modelData.state + "   " + modelData.component + "\n" + modelData.label
                                    + (modelData.detail ? "\n" + modelData.detail : "")
                                color: modelData.state === "DRIFT" ? Theme.dangerText : Theme.muted
                                font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.WrapAnywhere; elide: Text.ElideNone
                            }
                        }
                        Repeater {
                            model: root.setup.manual || []
                            Label {
                                required property var modelData
                                text: "Separate review · " + modelData.id + "\n" + modelData.reason
                                color: Theme.accent; Layout.fillWidth: true; wrapMode: Text.WordWrap; elide: Text.ElideNone
                            }
                        }
                        Label {
                            visible: (root.status.incoming_changes || []).length > 0
                            text: "Cached incoming source changes (not setup findings)\n" + (root.status.incoming_changes || []).join("\n")
                            color: Theme.muted; font.pixelSize: 12
                            Layout.fillWidth: true; wrapMode: Text.WrapAnywhere; elide: Text.ElideNone
                        }
                        Label {
                            objectName: "updates-details-end"
                            text: "Machine preferences\n" + (root.setup.profile || "Profile could not be loaded")
                            color: Theme.muted; font.pixelSize: 12
                            Layout.fillWidth: true; wrapMode: Text.WrapAnywhere; elide: Text.ElideNone
                        }
                        ActionButton {
                            objectName: "updates-profile"; text: "Machine settings…"
                            enabled: root.idle && !root.updating
                            hintShortcut: "Alt+M"
                            onClicked: service.configureSetup()
                        }
                        Label {
                            text: "Alt+R  Refresh · Alt+S  Review setup · Alt+M  Machine settings · Alt+U  Review update\nRepairs open in a terminal. Removal and authentication changes require separate approval."
                            color: Theme.muted; font.pixelSize: 11
                            Layout.fillWidth: true; wrapMode: Text.WordWrap; elide: Text.ElideNone
                        }
                    }
                }
            }
        }
        Flow {
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            spacing: 8
            ActionButton {
                id: checkButton
                objectName: "updates-check"; text: service.busy ? "Working…" : "Check for updates"
                enabled: root.idle && !root.updating && !!root.status.can_check
                primary: true; showShortcut: true; hintShortcut: "Alt+C"
                hint: "Check for incoming revisions online without applying changes."
                disabledHint: root.unavailable
                onClicked: service.check()
                onEnabledChanged: if (enabled && root.waitingForFocus) Qt.callLater(root.focusInitial)
            }
            ActionButton {
                id: applyButton
                objectName: "updates-apply"; text: "Review setup…"
                visible: root.needsSetup
                enabled: root.idle && !root.updating && !!root.setup.can_apply
                showShortcut: true; hintShortcut: "Alt+S"
                disabledHint: root.setup.apply_blocker || root.unavailable
                onClicked: service.applySetup()
            }
            ActionButton {
                id: updateButton
                objectName: "updates-update"; text: "Review update…"
                visible: root.needsDeployment
                enabled: root.idle && !root.updating && !!root.status.can_update
                showShortcut: true; hintShortcut: "Alt+U"
                disabledHint: root.unavailable
                onClicked: service.update()
            }
        }
        Label {
            text: root.needsSetup || root.needsDeployment ? "Changes open a review terminal. Nothing is applied on open."
                : "Checking and refreshing are read-only."
            color: Theme.muted; font.pixelSize: 11
            Layout.fillWidth: true; wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
    }
}
