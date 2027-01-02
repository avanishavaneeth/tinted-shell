// GitWidget.qml - repositories at a glance. Click to open the Git menu.
import Quickshell
import QtQuick
import "../core"

Item {
    id: w
    Component.onCompleted: GitState.watchers++
    Component.onDestruction: GitState.watchers--

    MouseArea {
        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
        onClicked: Quickshell.execDetached(["qs", "-c", Quickshell.shellDir, "ipc", "call", "git", "open"])
    }
    Column {
        anchors { fill: parent; margins: 18 }
        spacing: M3.space2
        Text { text: "Git"; color: M3.primary; font.family: M3.font; font.pixelSize: M3.titleSize; font.weight: M3.weightMedium }
        Text { visible: GitState.repos.length === 0; text: GitState.loaded ? "No repositories" : "Reading\u2026"
               color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: M3.bodySmallSize }
        Repeater {
            // repositories with something to do come first; show as many as fit
            model: GitState.repos.slice().sort((a, b) => (b.files.length + b.ahead + b.behind) - (a.files.length + a.ahead + a.behind))
                           .slice(0, Math.max(1, Math.floor((w.height - 70) / 28)))
            Item {
                id: row
                required property var modelData
                width: parent.width; height: 20
                Text { anchors.left: parent.left; anchors.right: value.left; anchors.rightMargin: M3.space2
                       elide: Text.ElideRight; text: row.modelData.name
                       color: M3.surfaceText; font.family: M3.font; font.pixelSize: M3.bodySmallSize }
                Text { id: value; anchors.right: parent.right; text: GitState.summary(row.modelData)
                       color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: M3.labelSize }
            }
        }
    }
}
