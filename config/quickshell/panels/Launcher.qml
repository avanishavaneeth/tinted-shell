// Launcher: used in Focus mode, or always if picked in Settings (see extras/launcher.sh).
// qs ipc call launcher toggle | open | close | calc | web | run
// Prefixes: /files  >commands  :emoji  ;clipboard  @windows  !tools  $snippets  =calc  +packages  ?web
// Ctrl+Enter searches DuckDuckGo for whatever is typed. Shift+Enter runs a command in a terminal.
// When no app matches, matching commands are listed instead.
import Quickshell
import Quickshell.Io
import QtQuick
import "../core"
import "../components"
import "../core/Calc.js" as Calc

Scope {
    id: root
    property bool opened: false
    property string query: ""
    property int cursor: 0
    property var found: []            // results from launcher.py
    property var favs: []

    // Embedded narrow-screen browser. QtWebEngine is imported only by the lazy-loaded component.
    property bool embeddedBrowserEnabled: true
    property bool browserOpen: false
    property string browserProvider: "DuckDuckGo"
    property string browserQuery: ""
    property string browserUrl: ""

    readonly property var modes: [
        { key: "apps", label: "Apps", prefix: "", icon: "grid" },
        { key: "files", label: "Files", prefix: "/", icon: "file" },
        { key: "commands", label: "commands", prefix: ">", icon: "terminal" },
        { key: "emoji", label: "emoji", prefix: ":", icon: "emoji" },
        { key: "clipboard", label: "clipboard", prefix: ";", icon: "clipboard" },
        { key: "wallpapers", label: "wallpapers", prefix: "#", icon: "image" },
        { key: "windows", label: "windows", prefix: "@", icon: "window" },
        { key: "tools", label: "tools", prefix: "!", icon: "tool" },
        { key: "snippets", label: "snippets", prefix: "$", icon: "snippet" },
        { key: "calc", label: "calc", prefix: "=", icon: "calc" },
        { key: "packages", label: "packages", prefix: "+", icon: "package" },
        { key: "web", label: "web", prefix: "?", icon: "search" }
    ]
    readonly property var mode: {
        const m = modes.find(x => x.prefix !== "" && query.startsWith(x.prefix))
        if (m) return m
        return Calc.looksLikeMath(query) ? modes[9] : modes[0]     // typing 60+9 goes straight to calc
    }
    readonly property string term: mode.prefix !== "" && query.startsWith(mode.prefix) ? query.slice(1) : query
    readonly property var value: mode.key === "calc" ? Calc.evaluate(term) : null
    readonly property var appHits: mode.key === "apps" ? apps(term, favs) : []
    readonly property bool fallback: mode.key === "apps" && term.trim() !== "" && appHits.length === 0
    readonly property string scriptMode: fallback ? "commands"
        : ["apps", "calc", "web", "wallpapers"].indexOf(mode.key) >= 0 ? "" : mode.key
    readonly property var webHit: term.trim() === "" ? []
        : [{ name: "Search the web for \u201c" + term.trim() + "\u201d", desc: "", kind: "web", arg: "" }]
    readonly property var results: mode.key === "calc" ? []
        : mode.key === "web" ? webHit
        : mode.key === "wallpapers" ? [{ name: "Open wallpaper picker", desc: "", kind: "exec", arg: ["qs", "ipc", "call", "wallpaper", "toggle"] }]
        : mode.key === "apps" ? (fallback ? found : appHits).concat(webHit)
        : found
    // long lists arrive 200 at a time; scrolling to the end asks for more
    property int limit: 200
    property real keepY: -1
    function more() {
        if (helper.running || (scriptMode !== "packages" && scriptMode !== "commands") || found.length < limit) return
        keepY = list.contentY
        limit += 200
        search()
    }

    function apps(q, favourites) {
        const s = q.trim().toLowerCase()
        const out = []
        const list = DesktopEntries.applications.values
        for (let i = 0; i < list.length; i++) {
            const a = list[i]
            if (a.noDisplay) continue
            const n = a.name.toLowerCase()
            const extra = ((a.genericName || "") + " " + (a.comment || "") + " " + (a.keywords ? a.keywords.join(" ") : "")).toLowerCase()
            const score = s === "" ? 1 : n.startsWith(s) ? 0 : n.indexOf(s) >= 0 ? 1 : extra.indexOf(s) >= 0 ? 2 : -1
            if (score < 0) continue
            out.push({ name: a.name, desc: a.comment || a.genericName || "", kind: "app", arg: a.id, entry: a,
                       fav: favourites.indexOf(a.id) >= 0, score: score })
        }
        return out.sort((a, b) => (b.fav - a.fav) || a.score - b.score || a.name.localeCompare(b.name))
    }

    function pick(m) {
        if (m.key === "wallpapers") { opened = false; Quickshell.execDetached(["qs", "ipc", "call", "wallpaper", "toggle"]); return }
        query = m.prefix + term
    }
    function browserSearchUrl(provider, q) {
        const encoded = encodeURIComponent(q.trim())
        if (provider === "Google") return "https://www.google.com/search?q=" + encoded
        if (provider === "Wikipedia") return "https://en.wikipedia.org/w/index.php?search=" + encoded
        return "https://duckduckgo.com/?q=" + encoded
    }
    function searchWeb() {
        const q = term.trim()
        if (q === "") return
        if (embeddedBrowserEnabled) {
            browserQuery = q
            browserUrl = browserSearchUrl(browserProvider, q)
            browserOpen = true
            if (browserLoader.item) {
                browserLoader.item.provider = browserProvider
                browserLoader.item.searchText = q
                browserLoader.item.navigate(browserUrl)
            }
            return
        }
        opened = false
        Quickshell.execDetached(["xdg-open", "https://duckduckgo.com/?q=" + encodeURIComponent(q)])
    }
    function closeBrowser() {
        browserOpen = false
        input.forceActiveFocus()
    }
    function activate(i, inTerminal) {
        // Web searches always leave Quickshell and open in the system browser.
        if (mode.key === "web") { searchWeb(); return }
        if (mode.key === "calc") {
            if (value === null) { searchWeb(); return }
            Quickshell.execDetached(["wl-copy", "--", String(value)])
            opened = false
            return
        }
        const r = results[i]
        if (!r || r.kind === "none") return
        if (r.kind === "web") { searchWeb(); return }
        opened = false
        const term_ = Quickshell.shellDir + "/scripts/run-in-terminal.sh"
        if (r.kind === "install") Quickshell.execDetached(["bash", term_, "install", r.arg])
        else if (r.kind === "run" && inTerminal) Quickshell.execDetached(["bash", term_, "run", r.arg])
        else if (r.kind === "app") r.entry.execute()
        else if (r.kind === "open") Quickshell.execDetached(["xdg-open", r.arg])
        else if (r.kind === "run") Quickshell.execDetached(["sh", "-c", r.arg])
        else if (r.kind === "copy") Quickshell.execDetached(["wl-copy", "--", r.arg])
        else if (r.kind === "clip") Quickshell.execDetached(["python3", Quickshell.shellDir + "/scripts/clip-helper.py", "copy", r.arg])
        else if (r.kind === "exec") later.run(r.arg)
    }
    // let the launcher leave before focusing a window or taking a screenshot
    Timer {
        id: later
        property var cmd: []
        interval: 350
        function run(c) { cmd = c; restart() }
        onTriggered: Quickshell.execDetached(cmd)
    }
    function toggleFav(id) {
        favs = favs.indexOf(id) >= 0 ? favs.filter(x => x !== id) : favs.concat([id])
        store.setText(JSON.stringify(favs))
    }
    FileView {
        id: store
        path: Quickshell.dataDir + "/launcher-favourites.json"
        printErrors: false
        onLoaded: { try { root.favs = JSON.parse(text()) } catch (e) {} }
    }

    // ---- script-backed modes: wait for a pause in typing, never run two at once ----
    onQueryChanged: { cursor = 0; limit = 200; keepY = -1; found = []; debounce.restart() }
    Timer { id: debounce; interval: 180; onTriggered: root.search() }
    property string asked: ""
    function search() {
        if (helper.running || scriptMode === "") return
        asked = query
        helper.command = ["python3", Quickshell.shellDir + "/scripts/launcher.py", scriptMode, term, String(limit)]
        helper.running = true
    }
    Process {
        id: helper
        stdout: StdioCollector { id: out }
        onExited: {
            if (root.asked !== root.query) { debounce.restart(); return }
            try { root.found = JSON.parse(out.text) } catch (e) { root.found = [] }
            if (root.keepY >= 0) { const y = root.keepY; root.keepY = -1; Qt.callLater(() => list.contentY = y) }
        }
    }

    Timer { id: unloadBrowser; interval: Motion.panel(480); onTriggered: if (!root.opened) root.browserOpen = false }

    function open(q) { browserOpen = false; query = q || ""; cursor = 0; opened = true }
    onOpenedChanged: {
        if (opened) PanelSwitcher.open("launcher")
        else {
            PanelSwitcher.close("launcher")
            unloadBrowser.restart()     // keep the page on screen while the card slides away
        }
    }
    Connections {
        target: PanelSwitcher
        function onActiveChanged() { if (PanelSwitcher.active !== "launcher" && root.opened) root.opened = false }
    }
    IpcHandler {
        target: "launcher"
        function toggle(): void { if (root.opened) root.opened = false; else root.open("") }
        function open(): void { root.open("") }
        function calc(): void { root.open("=") }
        function web(): void { root.open("?") }
        function run(): void { root.open(">") }
        // launcher.sh asks this: true = open this menu, false = Rofi
        function focusMode(): bool { return Preferences.focusMode || BarSettings.searchMenu }
        function close(): void { root.opened = false }
    }

    SlideCard {
        id: sheet
        name: "launcher"
        opened: root.opened
        grabKeyboard: true
        cardWidth: root.browserOpen ? 440 : 520
        cardHeight: root.browserOpen ? 760 : root.mode.key === "calc" ? 560 : 440
        onShown: input.forceActiveFocus()
        onDismissed: root.opened = false
        // glide between the wide list and the phone-width preview
        Behavior on cardWidth { enabled: root.opened; NumberAnimation { duration: Motion.panel(340); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
        Behavior on cardHeight { enabled: root.opened; NumberAnimation { duration: Motion.panel(340); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }

        Rectangle {
            id: field
            visible: !root.browserOpen
            x: 14; y: 14; width: parent.width - 28; height: 42; radius: Theme.circle(height)
            color: Theme.alpha(M3.surfaceText, 0.08)
            border.width: 1; border.color: input.activeFocus ? M3.primary : M3.outlineVariant
            LineIcon { x: 16; anchors.verticalCenter: parent.verticalCenter; name: "ui/" + (root.mode.key === "apps" ? "search" : root.mode.icon); size: 18; color: M3.primary }
            TextInput {
                id: input
                anchors { fill: parent; leftMargin: 48; rightMargin: 16 }
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                color: M3.surfaceText; selectionColor: M3.primaryContainer
                font.family: M3.font; font.pixelSize: 16
                text: root.query
                onTextEdited: root.query = text
                Text {          // says which section is open, since the buttons are icons only
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.term === ""
                    x: input.cursorRectangle.width + 4 + input.contentWidth
                    text: "Search " + root.mode.label.toLowerCase()
                    color: M3.surfaceVariantText; font: input.font
                }
                Keys.onEscapePressed: { if (root.browserOpen) root.closeBrowser(); else root.opened = false }
                Keys.onUpPressed: root.cursor = Math.max(0, root.cursor - 1)
                Keys.onDownPressed: root.cursor = Math.max(0, Math.min(root.results.length - 1, root.cursor + 1))
                Keys.onReturnPressed: event => { if (event.modifiers & Qt.ControlModifier) root.searchWeb(); else root.activate(root.cursor, event.modifiers & Qt.ShiftModifier) }
                Keys.onEnterPressed: event => { if (event.modifiers & Qt.ControlModifier) root.searchWeb(); else root.activate(root.cursor, event.modifiers & Qt.ShiftModifier) }
                Keys.onTabPressed: {
                    const i = root.modes.indexOf(root.mode)
                    const next = root.modes[(i + 1) % root.modes.length]
                    root.pick(next.key === "wallpapers" ? root.modes[(i + 2) % root.modes.length] : next)
                }
            }
        }

        Row {
            id: chips
            visible: !root.browserOpen
            x: 14; y: 64; spacing: 4
            Repeater {
                model: root.modes
                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool on: root.mode.key === modelData.key
                    width: (field.width - 4 * (root.modes.length - 1)) / root.modes.length
                    height: 30; radius: Theme.r(10)
                    color: on ? M3.primaryContainer : chipArea.containsMouse ? Theme.alpha(M3.surfaceText, 0.12) : "transparent"
                    LineIcon { anchors.centerIn: parent; name: "ui/" + chip.modelData.icon; size: 16
                               color: chip.on ? M3.primaryContainerText : M3.surfaceText }
                    MouseArea { id: chipArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { root.query = chip.modelData.prefix + root.term; input.forceActiveFocus() } }
                }
            }
        }

        ListView {
            id: list
            visible: root.mode.key !== "calc" && !root.browserOpen
            x: 14; y: 102; width: parent.width - 28; height: parent.height - y - 30
            clip: true; spacing: 2; boundsBehavior: Flickable.StopAtBounds
            model: root.results
            currentIndex: root.cursor
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
            onAtYEndChanged: if (atYEnd && count > 0) root.more()
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                width: list.width; height: 36; radius: Theme.r(11)
                color: root.cursor === index ? Theme.alpha(M3.surfaceText, 0.12) : "transparent"
                MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onPositionChanged: root.cursor = row.index; onClicked: root.activate(row.index) }
                Image {
                    id: appIcon
                    x: 10; anchors.verticalCenter: parent.verticalCenter
                    width: 22; height: 22; sourceSize: Qt.size(44, 44); asynchronous: true
                    source: row.modelData.entry && row.modelData.entry.icon ? Quickshell.iconPath(row.modelData.entry.icon, true) : ""
                }
                LineIcon { visible: appIcon.source == ""; x: 12; anchors.verticalCenter: parent.verticalCenter
                           name: "ui/" + ({ run: "terminal", web: "search", install: "package", open: "file" }[row.modelData.kind] || root.mode.icon)
                           size: 18; color: M3.surfaceText }
                Text {
                    id: title
                    x: 42; anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, parent.width - 76)
                    elide: Text.ElideRight; text: row.modelData.name; textFormat: Text.PlainText
                    color: M3.surfaceText; font.family: M3.font; font.pixelSize: 13
                }
                Text {          // short detail beside the name
                    anchors { left: title.right; leftMargin: 10; right: parent.right; rightMargin: 34; verticalCenter: parent.verticalCenter }
                    visible: width > 40; elide: Text.ElideRight; text: row.modelData.desc; textFormat: Text.PlainText
                    color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: 11
                }
                LineIcon {
                    visible: row.modelData.kind === "app"
                    x: parent.width - 32; anchors.verticalCenter: parent.verticalCenter
                    name: "ui/star"; size: 17; color: row.modelData.fav ? M3.primary : M3.outlineVariant
                    MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleFav(row.modelData.arg) }
                }
            }
        }

        // QtWebEngine is imported only when the user opens a web search.
        Loader {
            id: browserLoader
            // sized for the final card, so the page doesn't reflow while the card animates
            x: (parent.width - width) / 2
            y: 12
            width: Math.min(440, sheet.width - 32) - 24
            height: Math.min(760, sheet.height - 80) - 24
            active: root.browserOpen && root.embeddedBrowserEnabled
            visible: active
            source: "../components/LauncherBrowser.qml"
            onLoaded: {
                item.provider = root.browserProvider
                item.searchText = root.browserQuery
                item.navigate(root.browserUrl)
                item.focusPage()
            }
        }
        Connections {
            target: browserLoader.item
            enabled: browserLoader.item !== null
            function onProviderSelected(providerName) { root.browserProvider = providerName }
            function onCloseRequested() { root.closeBrowser() }
            function onDismissRequested() { root.opened = false }
        }

        // ---- calculator ----
        Item {
            visible: root.mode.key === "calc" && !root.browserOpen
            x: 14; y: 102; width: parent.width - 28; height: parent.height - y - 30
            Rectangle {
                id: screenBox
                width: parent.width; height: 92; radius: Theme.r(20); color: Theme.alpha(M3.surfaceText, 0.05)
                Column {
                    anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
                    Text { anchors.right: parent.right; text: root.term; color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: 13 }
                    Text { anchors.right: parent.right; text: root.value === null ? "\u2026" : String(root.value)
                           color: M3.surfaceText; font.family: M3.font; font.pixelSize: 34; font.weight: Font.Bold }
                }
                Rectangle {
                    visible: root.term.trim() !== ""
                    x: 12; anchors.verticalCenter: parent.verticalCenter
                    width: ddg.implicitWidth + 24; height: 32; radius: Theme.circle(height)
                    color: Theme.alpha(M3.surfaceText, 0.08)
                    Text { id: ddg; anchors.centerIn: parent; text: "Search DuckDuckGo"; color: M3.surfaceText; font.family: M3.font; font.pixelSize: 11 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.searchWeb() }
                }
            }
            Grid {
                id: pad
                y: screenBox.height + 8; columns: 4; spacing: 6
                Repeater {
                    model: ["C", "(", ")", "\u00f7", "7", "8", "9", "\u00d7", "4", "5", "6", "\u2212", "1", "2", "3", "+", "0", ".", "\u232b", "="]
                    delegate: Rectangle {
                        id: key
                        required property string modelData
                        width: (screenBox.width - 18) / 4
                        height: Math.max(20, (pad.parent.height - screenBox.height - 8 - 24) / 5)
                        radius: Theme.r(16)
                        color: modelData === "=" ? M3.primary
                             : Theme.alpha(M3.surfaceText, keyArea.pressed ? 0.18 : keyArea.containsMouse ? 0.12 : 0.07)
                        Text { anchors.centerIn: parent; text: key.modelData; font.family: M3.font; font.pixelSize: 18
                               color: key.modelData === "=" ? M3.primaryText : M3.surfaceText }
                        MouseArea {
                            id: keyArea
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const k = key.modelData
                                if (k === "C") root.query = "="
                                else if (k === "\u232b") root.query = "=" + root.term.slice(0, -1)
                                else if (k === "=") { if (root.value !== null) root.query = "=" + root.value }
                                else root.query = "=" + root.term + k
                                input.forceActiveFocus()
                            }
                        }
                    }
                }
            }
        }

        Text {
            visible: !root.browserOpen
            x: 20; y: parent.height - 26
            text: root.mode.key === "calc" ? "Enter copy result   \u00b7   Esc close"
                : helper.running && root.found.length === 0 ? (root.scriptMode === "packages" ? "Loading packages (slow the first time)\u2026" : "Searching\u2026")
                : root.scriptMode === "packages" ? "Enter install in terminal   \u00b7   Esc close"
                : root.scriptMode === "commands" ? "Enter run   \u00b7   Shift+Enter run in terminal"
                : "\u2191\u2193 move   \u00b7   Enter open   \u00b7   Esc close"
            color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: 11
        }
        Text {
            visible: !root.browserOpen && root.mode.key !== "calc" && root.results.length > 0
            x: parent.width - width - 20; y: parent.height - 26
            text: (root.cursor + 1) + "/" + root.results.length
            color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: 11
        }
    }
}
