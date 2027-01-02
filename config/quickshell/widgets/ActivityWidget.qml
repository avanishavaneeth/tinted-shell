// ActivityWidget.qml - a GitHub-style chart of how active you have been.
import Quickshell
import Quickshell.Io
import QtQuick
import "../core"

Item {
    id: w
    property var days: ({})
    property string source: "Reading\u2026"
    readonly property int cell: Math.max(6, Math.floor((height - 70) / 7) - 3)
    readonly property int weeks: Math.max(1, Math.min(53, Math.floor((width - 36 + 3) / (cell + 3))))
    property date today: new Date()

    Process {
        id: probe
        running: true
        command: ["python3", "-B", Quickshell.shellDir + "/scripts/activity.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const d = JSON.parse(text); w.days = d.days; w.source = d.source }
                catch (e) { w.source = "Could not read activity" }
            }
        }
    }
    Timer { interval: 1800000; repeat: true; running: true; onTriggered: { w.today = new Date(); probe.running = true } }

    Column {
        anchors { fill: parent; margins: 18 }
        spacing: 10
        Text { width: parent.width; elide: Text.ElideRight; text: "Activity  \u00b7  " + w.source
               color: M3.primary; font.family: M3.font; font.pixelSize: M3.bodySmallSize }
        Grid {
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
}
