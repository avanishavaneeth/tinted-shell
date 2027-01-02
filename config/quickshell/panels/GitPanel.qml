// Git menu: every repository as a checklist-style row; open one to see its files.
// qs ipc call git toggle
import Quickshell
import Quickshell.Io
import QtQuick
import "../core"
import "../components"

Scope {
    id: root
    property bool opened: false
    property string expanded: ""

    onOpenedChanged: {
        GitState.watchers += opened ? 1 : -1
        if (opened) PanelSwitcher.open("git")
        else PanelSwitcher.close("git")
    }
    Connections {
        target: PanelSwitcher
        function onActiveChanged() { if (PanelSwitcher.active !== "git") root.opened = false }
    }
    IpcHandler {
        target: "git"
        function toggle(): void { root.opened = !root.opened }
        function open(): void { root.opened = true }
        function close(): void { root.opened = false }
    }

    SlideCard {
        name: "git"
        opened: root.opened
        grabKeyboard: true
        cardWidth: 460
        cardHeight: 480
        onDismissed: root.opened = false

        Item {
            anchors { fill: parent; margins: M3.space6 }
            Text {
                id: title
                text: "Git status"
                color: M3.surfaceText; font.family: M3.font; font.pixelSize: M3.titleLargeSize; font.weight: M3.weightMedium
            }
            SettingsChip { anchors.right: parent.right; label: "Refresh"; onClicked: GitState.refresh() }
            Text {
                anchors.centerIn: parent
                visible: GitState.repos.length === 0
                text: GitState.loaded ? "No git repositories found" : "Reading\u2026"
                color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: M3.bodySize
            }
            ListView {
                anchors { left: parent.left; right: parent.right; top: title.bottom; bottom: parent.bottom; topMargin: M3.space4 }
                clip: true
                spacing: M3.space2
                boundsBehavior: Flickable.StopAtBounds
                model: GitState.repos
                delegate: Rectangle {
                    id: repo
                    required property var modelData
                    readonly property bool open: root.expanded === modelData.path
                    readonly property bool clean: !modelData.error && modelData.files.length === 0
                    width: ListView.view.width
                    height: head.height + (open ? files.implicitHeight + M3.space3 : 0)
                    radius: M3.cornerL
                    color: M3.surfaceContainerHigh
                    clip: true
                    Behavior on height { NumberAnimation { duration: Motion.panel(220); easing.type: Easing.OutCubic } }

                    Item {
                        id: head
                        width: parent.width; height: M3.rowMinHeight
                        Rectangle {                     // ticked when there is nothing to commit
                            id: box
                            x: M3.space4; anchors.verticalCenter: parent.verticalCenter
                            width: 18; height: 18; radius: Theme.r(6)
                            color: repo.clean ? M3.primary : "transparent"
                            border.width: repo.clean ? 0 : 2
                            border.color: repo.modelData.error ? M3.error : M3.outline
                            Text { anchors.centerIn: parent; visible: repo.clean; text: "\uf00c"
                                   color: M3.primaryText; font.family: M3.font; font.pixelSize: 11 }
                        }
                        Column {
                            anchors { left: box.right; right: tally.left; verticalCenter: parent.verticalCenter; leftMargin: M3.space3; rightMargin: M3.space3 }
                            Text { width: parent.width; elide: Text.ElideRight; text: repo.modelData.name
                                   color: M3.surfaceText; font.family: M3.font; font.pixelSize: M3.bodySize; font.weight: M3.weightMedium }
                            Text { width: parent.width; elide: Text.ElideRight; text: repo.modelData.branch
                                   color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: M3.microSize }
                        }
                        Text {
                            id: tally
                            anchors { right: parent.right; rightMargin: M3.space4; verticalCenter: parent.verticalCenter }
                            text: GitState.summary(repo.modelData)
                            color: repo.clean ? M3.surfaceVariantText : M3.primary
                            font.family: M3.font; font.pixelSize: M3.bodySmallSize
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.expanded = repo.open ? "" : repo.modelData.path }
                    }
                    Column {
                        id: files
                        x: M3.space4; y: head.height; width: parent.width - 2 * M3.space4; spacing: M3.space1
                        visible: repo.open
                        Text { visible: text !== ""; width: parent.width; wrapMode: Text.WrapAnywhere
                               text: repo.modelData.error || (repo.clean ? "Nothing to commit" : "")
                               color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: M3.labelSize }
                        Repeater {
                            model: repo.open ? repo.modelData.files.slice(0, 30) : []
                            Text {
                                required property var modelData
                                width: files.width; elide: Text.ElideMiddle
                                text: modelData.kind + "   " + modelData.name
                                color: M3.surfaceText; font.family: M3.font; font.pixelSize: M3.labelSize
                            }
                        }
                        Text { visible: repo.modelData.files.length > 30; text: "and " + (repo.modelData.files.length - 30) + " more"
                               color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: M3.labelSize }
                        SettingsChip { label: "Open terminal here"
                            onClicked: { Quickshell.execDetached(["kitty", "--directory", repo.modelData.path]); root.opened = false } }
                    }
                }
            }
        }
    }
}
