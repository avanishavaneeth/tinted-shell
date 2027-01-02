// ActivityWidget.qml - the "GitHub" widget: activity chart, local repository state, issues.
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
    Component.onCompleted: GitState.watchers++
    Component.onDestruction: GitState.watchers--
    readonly property int dirty: GitState.repos.filter(r => r.error || r.files.length || r.ahead || r.behind).length
    readonly property int chartHeight: 7 * cell + 18
    // repositories with something to do come first
    readonly property var sorted: GitState.repos.slice().sort((a, b) => (b.files.length + b.ahead + b.behind) - (a.files.length + a.ahead + a.behind))
    readonly property int rows: Math.max(0, Math.floor((height - chartHeight - 76) / 28))
    readonly property int activeDays: Object.keys(days).filter(k => days[k] > 0).length
    function saveUser() {
        const name = field.text.trim()
        if (!/^[A-Za-z0-9-]{1,39}$/.test(name)) return
        field.focus = false; details = false
        save.command = ["git", "config", "--global", "github.user", name]
        save.running = true
    }
    Process { id: save; onExited: probe.running = true }
    readonly property int cell: Math.max(6, Math.min(13, Math.floor(height * 0.4 / 7) - 3))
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
        visible: !w.details
        anchors { fill: parent; margins: 18 }
        Text { id: title; text: "GitHub"; color: M3.surfaceText; font.family: M3.font
               font.pixelSize: M3.titleSize; font.weight: M3.weightMedium }
        Text { anchors { left: title.right; leftMargin: 10; baseline: title.baseline }
               text: w.activeDays + " active days"; color: M3.surfaceVariantText
               font.family: M3.font; font.pixelSize: M3.labelSize }
        Grid {
            id: chart
            anchors { top: title.bottom; topMargin: 12; horizontalCenter: parent.horizontalCenter }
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
        Column {   // one line per repository: name, branch, state
            anchors { top: chart.bottom; topMargin: 12; left: parent.left; right: parent.right }
            spacing: 4
            Text { visible: GitState.repos.length === 0; text: GitState.loaded ? "No repositories" : "Reading\u2026"
                   color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: M3.labelSize }
            Repeater {
                model: w.sorted.slice(0, w.rows)
                Rectangle {
                    id: row
                    required property var modelData
                    width: parent.width; height: 24; radius: 8
                    color: Theme.alpha(M3.surfaceText, over.containsMouse ? 0.1 : 0.05)
                    Text { id: name; x: 10; width: parent.width * 0.38; anchors.verticalCenter: parent.verticalCenter
                           elide: Text.ElideRight; textFormat: Text.PlainText; text: row.modelData.name
                           color: M3.surfaceText; font.family: M3.font; font.pixelSize: M3.labelSize }
                    Text { anchors { left: name.right; leftMargin: 8; right: stateText.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                           elide: Text.ElideRight; textFormat: Text.PlainText; text: "\u2387 " + row.modelData.branch
                           color: M3.primary; font.family: M3.font; font.pixelSize: M3.labelSize }
                    Text { id: stateText; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                           text: GitState.summary(row.modelData)
                           color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: M3.labelSize }
                    MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: Quickshell.execDetached(["qs", "-c", Quickshell.shellDir, "ipc", "call", "git", "open"]) }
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
        anchors { top: parent.top; right: parent.right; topMargin: 23; rightMargin: 20 }
        width: 10; height: 10; radius: 5
        color: w.issues && w.issues.count > 0 ? M3.error : w.user === "" ? M3.surfaceVariantText : M3.primary
        MouseArea { anchors.fill: parent; anchors.margins: -9; cursorShape: Qt.PointingHandCursor
                    onClicked: w.details = !w.details }
    }
}
