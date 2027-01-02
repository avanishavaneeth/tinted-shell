// ActivityWidget.qml - a GitHub-style chart of how active you have been.
import Quickshell
import Quickshell.Io
import QtQuick
import "../core"

Item {
    id: w
    property var days: ({})
    property string user: ""
    property var issues: null            // null: not set up or unreachable
    property bool details: false
    readonly property bool typing: field.activeFocus
    function saveUser() {
        const name = field.text.trim()
        if (!/^[A-Za-z0-9-]{1,39}$/.test(name)) return
        field.focus = false; details = false
        save.command = ["git", "config", "--global", "github.user", name]
        save.running = true
    }
    Process { id: save; onExited: probe.running = true }
    readonly property int cell: Math.max(6, Math.floor((height - 44) / 7) - 3)
    readonly property int weeks: Math.max(1, Math.min(53, Math.floor((width - 36 + 3) / (cell + 3))))
    property date today: new Date()

    Process {
        id: probe
        running: true
        command: ["python3", "-B", Quickshell.shellDir + "/scripts/activity.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const d = JSON.parse(text); w.days = d.days; w.user = d.user; w.issues = d.issues }
                catch (e) { console.warn("activity:", e) }
            }
        }
    }
    Timer { interval: 1800000; repeat: true; running: true; onTriggered: { w.today = new Date(); probe.running = true } }

    Item {
        anchors { fill: parent; margins: 18 }
        Grid {
            visible: !w.details
            anchors.centerIn: parent
            rows: 7; flow: Grid.TopToBottom; spacing: 3
            Repeater {
                model: w.weeks * 7
                Rectangle {
                    required property int index
                    // last column is this week, Sunday at the top
                    readonly property date day: new Date(w.today.getFullYear(), w.today.getMonth(),
                        w.today.getDate() - w.today.getDay() - (w.weeks - 1) * 7 + index, 12)
                    readonly property int level: w.days[Qt.formatDate(day, "yyyy-MM-dd")] || 0
                    width: w.cell; height: w.cell; radius: 3
                    visible: index < (w.weeks - 1) * 7 + w.today.getDay() + 1
                    color: level === 0 ? Theme.alpha(M3.surfaceText, 0.08) : Theme.alpha(M3.primary, 0.25 + level * 0.1875)
                }
            }
        }
    }

    // open issues, and where to set your username
    Column {
        visible: w.details
        anchors { fill: parent; margins: 16; rightMargin: 30 }
        spacing: 6
        Text { text: w.user === "" ? "Add your GitHub username" : w.issues === null ? "Could not load issues"
                   : w.issues.count + " open issues"
               color: M3.primary; font.family: M3.font; font.pixelSize: M3.bodySmallSize }
        ListView {
            width: parent.width; height: parent.height - 58
            clip: true; spacing: 4
            model: w.issues ? w.issues.items : []
            delegate: Text {
                required property var modelData
                width: ListView.view.width; elide: Text.ElideRight; textFormat: Text.PlainText
                text: modelData.repo + ": " + modelData.title
                color: M3.surfaceText; font.family: M3.font; font.pixelSize: M3.labelSize
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached(["xdg-open", parent.modelData.url]) }
            }
        }
        Rectangle {
            width: parent.width; height: 28; radius: 8
            color: Theme.alpha(M3.surfaceText, 0.08)
            TextInput {
                id: field
                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true
                text: w.user
                color: M3.surfaceText; font.family: M3.font; font.pixelSize: M3.labelSize
                onAccepted: w.saveUser()
                Keys.onEscapePressed: { focus = false; w.details = false }
                Text { anchors.verticalCenter: parent.verticalCenter; visible: parent.text === ""
                       text: "GitHub username, then Enter"; color: M3.surfaceVariantText; font: parent.font }
            }
        }
    }

    Rectangle {   // corner dot: red when there are open issues
        anchors { top: parent.top; right: parent.right; margins: 10 }
        width: 10; height: 10; radius: 5
        color: w.issues && w.issues.count > 0 ? M3.error : w.user === "" ? M3.surfaceVariantText : M3.primary
        MouseArea { anchors.fill: parent; anchors.margins: -9; cursorShape: Qt.PointingHandCursor
                    onClicked: w.details = !w.details }
    }
}
