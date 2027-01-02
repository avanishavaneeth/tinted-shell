// GitState.qml - git status for the Git menu and widget. Reads only while one of them is showing.
pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root
    property var repos: []
    property bool loaded: false
    property int watchers: 0            // menu and widgets currently showing
    onWatchersChanged: if (watchers > 0) refresh()

    function refresh() { probe.running = true }
    function summary(r) {
        if (r.error) return "Unavailable"
        const parts = []
        if (r.files.length) parts.push(r.files.length + (r.files.length === 1 ? " change" : " changes"))
        if (r.ahead) parts.push("\u2191" + r.ahead)
        if (r.behind) parts.push("\u2193" + r.behind)
        return parts.length ? parts.join("  ") : "Clean"
    }

    Process {
        id: probe
        command: ["python3", Quickshell.shellDir + "/scripts/gitstatus.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.repos = JSON.parse(text); root.loaded = true }
                catch (e) { console.warn("gitstatus:", e) }
            }
        }
    }
    Timer { interval: 20000; repeat: true; running: root.watchers > 0; onTriggered: root.refresh() }
}
