// FocusFilesPage.qml - one search pill for your documents (name, optionally text inside) and the
// web, plus Recent and Browse views of the folders in focus.json "documents" (default ~/Documents).
// Web: type "yt lecture", "g topic", "w term", "gh repo" to search a site; anything else uses DuckDuckGo.
import Quickshell
import QtQuick
import "../core"
import "../components"
import "../bar"
import "../panels"
import "../focus"
import "../widgets"
import "../stage"
import "../lock"

Item {
    id: page
    property bool active: false

    property string view: "recent"        // recent | browse
    property var items: []
    property string folder: ""
    property string parentFolder: ""
    property string error: ""
    property bool inText: false
    property bool searching: false
    readonly property string q: field.text.trim()

    readonly property var bangs: ({ g: "https://www.google.com/search?q=", yt: "https://www.youtube.com/results?search_query=",
        w: "https://en.wikipedia.org/w/index.php?search=", gh: "https://github.com/search?q=", ddg: "https://duckduckgo.com/?q=" })
    function webUrl(text) {
        const m = text.match(/^(\w+)\s+(.+)$/)
        if (m && bangs[m[1].toLowerCase()]) return bangs[m[1].toLowerCase()] + encodeURIComponent(m[2])
        return "https://duckduckgo.com/?q=" + encodeURIComponent(text)
    }
    function web() { if (q !== "") Quickshell.execDetached(["xdg-open", webUrl(q)]) }

    // ---- file tree ------------------------------------------------------------------
    ListModel { id: tree }
    function node(it, depth, guides, last) {
        return { path: it.path, name: it.name, dir: it.dir, ext: it.ext, size: it.size, modified: it.modified,
                 snippet: it.snippet || "", line: it.line || 0, depth: depth, guides: guides, last: last, open: false }
    }
    function fill(at, list, depth, guides) {
        for (let i = 0; i < list.length; i++) tree.insert(at + i, node(list[i], depth, guides, i === list.length - 1))
    }
    function toggle(i) {
        const n = tree.get(i), path = n.path, depth = n.depth
        if (n.open) {
            tree.setProperty(i, "open", false)
            while (i + 1 < tree.count && tree.get(i + 1).depth > depth) tree.remove(i + 1)
            return
        }
        tree.setProperty(i, "open", true)
        FocusState.run(["ls", path], d => {
            if (!d || !d.ok) { page.error = d && d.error ? d.error : "Could not read folder"; return }
            for (let k = 0; k < tree.count; k++) {
                const m = tree.get(k)
                if (m.path !== path) continue
                // skip if closed again, or already filled, while we were waiting
                if (m.open && !(k + 1 < tree.count && tree.get(k + 1).depth > depth))
                    page.fill(k + 1, d.items, depth + 1, depth === 0 ? "" : m.guides + (m.last ? "0" : "1"))
                return
            }
        })
    }
    onItemsChanged: { tree.clear(); fill(0, items, 0, "") }

    function take(d) {
        searching = false
        if (d && d.ok) { error = ""; items = d.items; if (d.path !== undefined) { folder = d.path; parentFolder = d.parent } }
        else { error = d && d.error ? d.error : "Could not read files"; items = [] }
    }
    function load() {
        if (q !== "") {
            searching = true
            FocusState.run(inText ? ["search", q, "--content"] : ["search", q], d => page.take(d))
        } else if (view === "recent") {
            FocusState.run(["recent", "--limit", "14"], d => page.take(d))
        } else {
            FocusState.run(folder !== "" ? ["ls", folder] : ["ls"], d => page.take(d))
        }
    }
    function openItem(it) {
        if (it.dir) {
            view = "browse"
            folder = it.path
            field.text = ""
            load()
            return
        }
        // Focus Hub always opens through Obsidian (focusctl prepares a vault link / note).
        // Outside the hub, open-file.sh routes by type: nvim for code, LibreOffice for office, PDF reader for PDFs.
        FocusState.run(["open", it.path], d => {
            if (!d || !d.ok) page.error = d && d.error ? d.error : "Could not open"
            else Quickshell.execDetached(["qs", "ipc", "call", "focushub", "close"])
        })
    }
    onActiveChanged: if (active) { load(); Qt.callLater(() => field.forceActiveFocus()) }
    onViewChanged: if (active && q === "") load()
    onInTextChanged: if (q !== "") load()
    Timer { id: debounce; interval: 260; onTriggered: page.load() }

    // Map file/folder → SVG icon name (assets/icons/). No Nerd Font glyphs —
    // those were rendering as the broken "swiggy" symbols on some systems.
    function iconName(it) {
        if (it.dir) return it.open ? "folder-open" : "folder"
        const e = (it.ext || "").toLowerCase()
        if (e === "pdf") return "file-pdf"
        if (e === "md" || e === "txt" || e === "org" || e === "canvas" || e === "rst") return "file-text"
        if (e === "png" || e === "jpg" || e === "jpeg" || e === "webp" || e === "svg" || e === "gif") return "image"
        if (e === "zip" || e === "gz" || e === "xz" || e === "tar" || e === "7z") return "archive"
        if (e === "py" || e === "js" || e === "ts" || e === "qml" || e === "rs" || e === "go" ||
            e === "lua" || e === "c" || e === "cpp" || e === "h" || e === "java") return "code"
        return "file"
    }
    function iconColor(it) {
        if (it.dir) return Look.accent
        const e = (it.ext || "").toLowerCase()
        if (e === "pdf") return Theme.cDanger || "#e06c75"
        if (e === "md" || e === "txt" || e === "org" || e === "canvas") return Look.accent
        if (e === "png" || e === "jpg" || e === "jpeg" || e === "webp" || e === "svg" || e === "gif") return "#61afef"
        if (e === "py" || e === "js" || e === "ts" || e === "qml" || e === "rs") return "#98c379"
        return Look.inkDim
    }
    function size(b) {
        if (b < 1024) return b + " B"
        if (b < 1048576) return Math.round(b / 1024) + " KB"
        return (b / 1048576).toFixed(1) + " MB"
    }
    function ago(iso) {
        const d = new Date(iso), diff = (Date.now() - d.getTime()) / 60000
        if (diff < 60) return Math.max(1, Math.round(diff)) + " min ago"
        if (diff < 1440) return Math.round(diff / 60) + " h ago"
        if (diff < 10080) return Math.round(diff / 1440) + " d ago"
        return Qt.formatDate(d, "d MMM yyyy")
    }

    // ---- search pill -------------------------------------------------------------------
    Item {
        id: bar
        anchors.top: parent.top
        anchors.left: parent.left; anchors.right: parent.right
        height: 48
        Rectangle {
            anchors.fill: parent; radius: height / 2; color: "transparent"
            border.width: field.activeFocus ? 2 : 1
            border.color: field.activeFocus ? Look.accent : Theme.alpha(Theme.cFg, 0.18)
            Behavior on border.color { ColorAnimation { duration: Motion.panel(160) } }
        }
        Rectangle { anchors.fill: parent; anchors.margins: 3; radius: height / 2; color: Look.tonal }
        Text {
            id: lens
            anchors.left: parent.left; anchors.leftMargin: 20; anchors.verticalCenter: parent.verticalCenter
            text: "󰍉"; color: Look.inkDim; font.pixelSize: 17
        }
        TextInput {
            id: field
            anchors.left: lens.right; anchors.leftMargin: 12
            anchors.right: chips.left; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            color: Look.ink; font.family: Appearance.font; font.pixelSize: 15; clip: true
            onTextChanged: debounce.restart()
            Keys.onReturnPressed: event => { if (event.modifiers & Qt.ControlModifier) page.web(); else if (page.items.length > 0 && page.q !== "") page.openItem(page.items[0]); else page.web() }
            Keys.onEnterPressed: event => { if (page.items.length > 0 && page.q !== "") page.openItem(page.items[0]); else page.web() }
            Text {
                visible: field.text === ""
                text: "Search your files or the web"
                color: Look.inkFaint; font: field.font
            }
        }
        Row {
            id: chips
            anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            FocusButton { label: "In text"; size: 32; selected: page.inText; onClicked: page.inText = !page.inText }
            FocusButton { glyph: "󰖟"; size: 32; fontSize: 15; enabled: page.q !== ""; onClicked: page.web() }
        }
    }

    // ---- view switch + location (breadcrumbs-style) --------------------------------------
    Row {
        id: tabs
        anchors.top: bar.bottom; anchors.topMargin: 14
        spacing: 8
        FocusButton {
            label: "Recent"; size: 32
            selected: page.view === "recent" && page.q === ""
            onClicked: { page.view = "recent"; field.text = ""; page.load() }
        }
        FocusButton {
            label: "Browse"; size: 32
            selected: page.view === "browse" && page.q === ""
            onClicked: { page.view = "browse"; field.text = ""; page.load() }
        }
        FocusButton {
            visible: page.view === "browse" && page.q === "" && page.parentFolder !== ""
            glyph: "󰁍"; size: 32
            onClicked: { page.folder = page.parentFolder; page.load() }
        }
        // Current path chip
        Rectangle {
            visible: page.view === "browse" && page.q === "" && page.folder !== ""
            height: 32; radius: 16
            color: Look.tonal
            width: Math.min(pathLabel.implicitWidth + 24, 280)
            Text {
                id: pathLabel
                anchors.centerIn: parent
                width: parent.width - 20
                elide: Text.ElideLeft
                horizontalAlignment: Text.AlignHCenter
                text: page.folder.replace(Quickshell.env("HOME") || "", "~")
                color: Look.inkDim
                font.family: Appearance.font; font.pixelSize: 11
            }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    // jump to parent if possible
                    if (page.parentFolder) { page.folder = page.parentFolder; page.load() }
                }
            }
        }
    }
    Text {
        anchors.verticalCenter: tabs.verticalCenter
        anchors.right: parent.right
        width: Math.max(80, parent.width - tabs.width - 24)
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideLeft
        clip: true
        text: page.q !== "" ? (page.searching ? "Searching…" : page.items.length + " found")
              : (page.view === "browse" ? "" : "Latest changes in your documents")
        color: Look.inkFaint
        font.family: Appearance.font; font.pixelSize: 11
    }

    ListView {
        id: list
        anchors.top: tabs.bottom; anchors.topMargin: 12
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        clip: true
        model: tree
        boundsBehavior: Flickable.StopAtBounds
        add: Transition { ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.panel(220) }
            NumberAnimation { property: "x"; from: -14; to: 0; duration: Motion.panel(280); easing.type: Easing.OutCubic } } }
        remove: Transition { NumberAnimation { property: "opacity"; to: 0; duration: Motion.panel(120) } }
        displaced: Transition {
            NumberAnimation { property: "y"; duration: Motion.panel(220); easing.type: Easing.OutCubic }
            NumberAnimation { properties: "opacity"; to: 1; duration: Motion.panel(120) }
            NumberAnimation { property: "x"; to: 0; duration: Motion.panel(120) } }
        delegate: Item {
            id: row
            required property var model
            required property int index
            readonly property int indent: 24
            readonly property color wire: Theme.alpha(Look.ink, 0.2)
            width: ListView.view.width
            height: model.snippet ? 52 : 36
            Repeater {   // lines of the folders above that still have more below
                model: row.model.guides.length
                delegate: Rectangle {
                    required property int index
                    visible: row.model.guides[index] === "1"
                    x: 18 + index * row.indent; width: 1; height: row.height; color: row.wire
                }
            }
            Item {       // this row's own elbow, drawn in when it appears
                visible: row.model.depth > 0
                x: 18 + (row.model.depth - 1) * row.indent
                property real grow: 0
                NumberAnimation on grow { from: 0; to: 1; duration: Motion.panel(320) }
                Rectangle { width: 1; height: (row.model.last ? row.height / 2 : row.height) * parent.grow; color: row.wire }
                Rectangle { y: row.height / 2; width: 14 * parent.grow; height: 1; color: row.wire }
            }
            Rectangle {
                anchors.fill: parent; anchors.leftMargin: 6 + row.model.depth * row.indent; anchors.margins: 1
                radius: Look.rChip
                color: ma.containsMouse ? Look.tonal : "transparent"
                LineIcon {
                    id: ic
                    x: 6; anchors.verticalCenter: parent.verticalCenter
                    name: page.iconName(row.model)
                    color: page.iconColor(row.model)
                    size: 18
                }
                Column {
                    anchors.left: ic.right; anchors.leftMargin: 10
                    anchors.right: meta.left; anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    Text { width: parent.width; elide: Text.ElideMiddle; text: row.model.name
                           color: Look.ink; font.family: Appearance.font; font.pixelSize: 13 }
                    Text { visible: row.model.snippet !== ""; width: parent.width; elide: Text.ElideRight
                           text: "line " + row.model.line + "  " + row.model.snippet
                           color: Look.inkFaint; font.family: Appearance.font; font.pixelSize: 11 }
                }
                Text {
                    id: meta
                    anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                    text: row.model.dir ? "" : page.size(row.model.size) + "  ·  " + page.ago(row.model.modified)
                    color: Look.inkFaint; font.family: Appearance.font; font.pixelSize: 11
                }
            }
            MouseArea {
                id: ma
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: row.model.dir ? page.toggle(row.index) : page.openItem(row.model)
            }
        }
        Text {
            visible: page.items.length === 0 && !page.searching
            anchors.centerIn: parent
            width: parent.width - 40; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
            text: page.error !== "" ? page.error
                : (page.q !== "" ? "No file matches. Press Enter to search the web instead." : "Nothing here.")
            color: page.error !== "" ? Theme.cDanger : Look.inkFaint
            font.family: Appearance.font; font.pixelSize: 12
        }
    }
}
