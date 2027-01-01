pragma Singleton
// Launcher icons. Quickshell.iconPath() does not notice a regenerated icon theme,
// so use the recoloured SVGs written by themectl.py directly.
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root
    readonly property string dir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/icons/Quickshell-Icons"
    property var names: ({})
    property string rev: ""

    FileView {
        id: list
        path: root.dir + "/.apps.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const d = JSON.parse(text())
                const n = {}
                for (const i of d.icons) n[i] = true
                root.names = n
                root.rev = d.rev
            } catch (e) { /* keep the last good list */ }
        }
    }
    function refresh() { list.reload() }

    function path(icon) {
        if (!icon) return ""
        // "#rev" makes Image load the new colours instead of its cached copy
        if (names[icon] === true) return "file://" + dir + "/scalable/apps/" + icon + ".svg#" + rev
        return Quickshell.iconPath(icon, true)
    }
}
