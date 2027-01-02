// DesktopWidgets.qml - Material 3 desktop widgets you arrange by drag and drop.
//
//   qs ipc call desktopwidgets toggleEdit     enter / leave edit mode
//   qs ipc call desktopwidgets add clock      (clock | calendar | system | media | battery | photo |
//                                              visualizer | stopwatch | world | date | notes | year)
//   qs ipc call desktopwidgets photo /path/to.jpg   put a picture in the newest photo widget
//   qs ipc call desktopwidgets reset          remove every widget (also the "Remove all" button in edit mode)
//
// One transparent fullscreen window per monitor sits on the Bottom layer (above the
// wallpaper, below app windows). The input mask only covers the cards, so clicks anywhere
// else fall through to the desktop. Layout is saved in desktop-widgets.json.
pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import Qt.labs.folderlistmodel
import "../core"
import "../components"
import "../bar"
import "../panels"
import "../focus"
import "../widgets"
import "../stage"
import "../lock"

Scope {
    id: root

    property bool editMode: false
    property int zTop: 1
    property bool loaded: false
    // any note widget needs the keyboard, so the layer asks for focus on demand
    property bool hasNotes: false
    property bool confirmClear: false
    onEditModeChanged: { revealed = ""; hideMenu = false; if (!editMode) { confirmClear = false; trayOpen = false } }
    // any panel or menu open: every widget fades out until it closes
    readonly property bool covered: ShellState.panelOpen
    onCoveredChanged: if (covered) { revealed = ""; hideTimer.stop() }
    function clearAll() { widgets.clear(); refreshFlags(); confirmClear = false; saveTimer.restart() }
    property var placed: ({})          // type -> how many are on the desktop
    function refreshFlags() {
        var n = ({})
        for (var i = 0; i < widgets.count; i++) { var t = widgets.get(i).wtype; n[t] = (n[t] || 0) + 1 }
        placed = n
        hasNotes = !!n.notes
    }
    function removeType(type) {
        for (var i = widgets.count - 1; i >= 0; i--) if (widgets.get(i).wtype === type) widgets.remove(i)
        tuckRev++; refreshFlags(); saveTimer.restart()
    }

    property bool trayOpen: false         // the Widgets menu in edit mode
    readonly property var catalog: [
        { type: "activity", label: "GitHub", glyph: "\uf1d3", w: 420, h: 220 },
        { type: "clock",    label: "Clock",    glyph: "\uf017", w: 240, h: 240 },
        { type: "calendar", label: "Calendar", glyph: "\uf073", w: 304, h: 336 },
        { type: "system",   label: "System",   glyph: "\uf2db", w: 288, h: 216 },
        { type: "media",    label: "Media",    glyph: "\uf001", w: 400, h: 168 },
        { type: "visualizer", label: "Visualizer", glyph: "\uf1fe", w: 420, h: 190 },
        { type: "battery",  label: "Battery",  glyph: "\uf240", w: 240, h: 240 },
        { type: "photo",    label: "Photo",    glyph: "\uf03e", w: 240, h: 240 },
        { type: "stopwatch", label: "Stopwatch", glyph: "\uf2f2", w: 240, h: 240 },
        { type: "world",    label: "World",    glyph: "\uf0ac", w: 288, h: 216 },
        { type: "date",     label: "Date",     glyph: "\uf133", w: 240, h: 240 },
        { type: "notes",    label: "Notes",    glyph: "\uf249", w: 240, h: 240 },
        { type: "year",     label: "Year",     glyph: "\uf111", w: 240, h: 240 },
        { type: "weather",  label: "Weather",  glyph: "\uf185", w: 460, h: 330 },
        { type: "focus",    label: "Pomodoro", glyph: "\uf252", w: 240, h: 280 }
    ]
    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string savedDir: Quickshell.shellDir + "/pictures"
    function entry(type) {
        for (var i = 0; i < catalog.length; i++) if (catalog[i].type === type) return catalog[i]
        return null
    }

    // ---- hide to a corner or a side ------------------------------------------------
    property bool autoHide: true          // master switch (edit mode)
    property var stays: ({})              // widget types that never auto-hide
    property bool hideMenu: false         // the Auto-hide menu in edit mode
    function saveHide() { hideStore.setText(JSON.stringify({ on: autoHide, stays: Object.keys(stays) })) }
    function toggleHides(type) {
        var s = Object.assign({}, stays)
        if (s[type]) delete s[type]
        else s[type] = true
        stays = s
        revealed = ""; hideTimer.stop(); tuckRev++
        saveHide()
    }
    property string revealed: ""          // "screen|widget id": the one widget popped out
    property int inUse: 0                 // popped-out widget is being pressed or typed in
    property int pressing: 0              // mouse button held on it
    property int tuckRev: 0               // bumps when positions change
    readonly property int edgeGap: 100    // this close to an edge = hidden there
    // zone: "tl" "tr" "bl" "br" (corner), "t" "b" "l" "r" (side) or "" (stays on the desktop)
    function cornerOf(x, y, wd, h, sw, sh) {
        var v = y <= edgeGap ? "t" : sh - y - h <= edgeGap ? "b" : ""
        var s = x <= edgeGap ? "l" : sw - x - wd <= edgeGap ? "r" : ""
        return v + s
    }
    // -1 / 0 / +1: which way a zone lies on each axis
    function dirX(zone) { return zone.indexOf("l") >= 0 ? -1 : zone.indexOf("r") >= 0 ? 1 : 0 }
    function dirY(zone) { return zone.indexOf("t") >= 0 ? -1 : zone.indexOf("b") >= 0 ? 1 : 0 }
    // how far the widgets of one zone reach in from their edges, and the box around them
    // ("" = any zone; `only` = measure just that widget)
    function reach(scr, zone, only) {
        tuckRev
        var fx = 0, fy = 0, n = 0, x0 = scr.width, y0 = scr.height, x1 = 0, y1 = 0
        for (var i = 0; i < widgets.count; i++) {
            var m = widgets.get(i)
            if (stays[m.wtype] || (only && m.wid !== only) || (m.wscreen !== "" && m.wscreen !== scr.name)) continue
            var c = cornerOf(m.wx, m.wy, m.ww, m.wh, scr.width, scr.height)
            if (!c || (zone && c !== zone)) continue
            fx = Math.max(fx, dirX(c) < 0 ? m.wx + m.ww : dirX(c) > 0 ? scr.width - m.wx : 0)
            fy = Math.max(fy, dirY(c) < 0 ? m.wy + m.wh : dirY(c) > 0 ? scr.height - m.wy : 0)
            x0 = Math.min(x0, m.wx); y0 = Math.min(y0, m.wy)
            x1 = Math.max(x1, m.wx + m.ww); y1 = Math.max(y1, m.wy + m.wh)
            n++
        }
        return { x: fx, y: fy, n: n, x0: x0, y0: y0, x1: x1, y1: y1 }
    }
    readonly property bool watching: autoHide && !editMode && !covered && Quickshell.screens.some(s => reach(s, "").n > 0)
    // the hidden widget whose spot the pointer is on ("" = none). The spot stretches to the
    // screen edge it hides behind, so flicking into a corner still finds it.
    function widgetAt(scr, x, y, keep) {
        var found = ""
        for (var i = 0; i < widgets.count; i++) {
            var m = widgets.get(i)
            if (stays[m.wtype] || (m.wscreen !== "" && m.wscreen !== scr.name)) continue
            var c = cornerOf(m.wx, m.wy, m.ww, m.wh, scr.width, scr.height)
            if (!c) continue
            var pad = m.wid === keep ? 24 : 0          // a little slack so it doesn't flicker
            var x0 = dirX(c) < 0 ? 0 : m.wx - pad, x1 = dirX(c) > 0 ? scr.width : m.wx + m.ww + pad
            var y0 = dirY(c) < 0 ? 0 : m.wy - pad, y1 = dirY(c) > 0 ? scr.height : m.wy + m.wh + pad
            if (x < x0 || x > x1 || y < y0 || y > y1) continue
            if (m.wid === keep) return keep
            found = m.wid                              // later widgets are drawn on top
        }
        return found
    }
    function track(px, py, busy) {
        // a window or side panel is open there: put the widget away, whatever it was doing
        var shownOn = revealed.split("|")[0]
        var blind = busy.indexOf("*") >= 0 || covered    // "*": window list unreadable
        if (shownOn && (blind || busy.indexOf(shownOn) >= 0)) { revealed = ""; hideTimer.stop() }
        if (blind) return
        for (var i = 0; i < Quickshell.screens.length; i++) {
            // Hyprland reports unscaled pixels
            var s = Quickshell.screens[i], x = (px - s.x) / uiScale, y = (py - s.y) / uiScale
            if (x < 0 || y < 0 || x >= s.width || y >= s.height) continue
            if (busy.indexOf(s.name) >= 0) continue
            var keep = revealed.startsWith(s.name + "|") ? revealed.split("|")[1] : ""
            if (keep && pressing > 0) { hideTimer.stop(); return }      // mid-drag on a slider etc.
            var at = widgetAt(s, x, y, keep)
            if (at) { revealed = s.name + "|" + at; hideTimer.stop(); return }
        }
        if (revealed !== "" && inUse === 0 && !hideTimer.running) hideTimer.start()
    }
    Timer { id: hideTimer; interval: 600; onTriggered: root.revealed = "" }
    // asking Hyprland for the pointer means nothing invisible ever blocks your clicks
    Process {
        running: root.watching
        command: ["python3", "-u", Quickshell.shellDir + "/scripts/widgetwatch.py"]
        stdout: SplitParser {
            onRead: data => { try { var d = JSON.parse(data); root.track(d.x, d.y, d.busy) } catch (e) {} }
        }
    }
    FileView {
        id: hideStore
        path: Quickshell.shellDir + "/widget-autohide.json"
        watchChanges: false
        printErrors: false
        onLoaded: {
            try {
                var d = JSON.parse(hideStore.text())
                if (typeof d === "boolean") { root.autoHide = d; return }    // the old format
                var s = ({})
                for (var i = 0; i < (d.stays || []).length; i++) s[d.stays[i]] = true
                root.stays = s
                root.autoHide = d.on !== false
                root.tuckRev++
            } catch (e) {}
        }
    }
    function toggleAutoHide() { autoHide = !autoHide; revealed = ""; hideTimer.stop(); saveHide() }

    // UI scale (Settings > Appearance). Positions are saved as at 100%: a scaled screen is a
    // different size in Qt's units, so keep each widget's place in the free space.
    readonly property real uiScale: Number(Quickshell.env("QT_SCALE_FACTOR")) || 1
    function refit(v, size, from, to) { return from > size ? v * Math.max(0, to - size) / (from - size) : v }
    function screenFor(name) {
        for (var i = 0; i < Quickshell.screens.length; i++)
            if (Quickshell.screens[i].name === name) return Quickshell.screens[i]
        return Quickshell.screens[0]
    }

    // ---- storage ---------------------------------------------------------------
    ListModel { id: widgets }     // roles: wid, wtype, wx, wy, ww, wh, wscreen

    FileView {
        id: store
        path: Quickshell.shellDir + "/desktop-widgets.json"
        watchChanges: false
        onLoaded: {
            if (root.loaded) return
            try {
                var arr = JSON.parse(store.text())
                if (Array.isArray(arr)) {
                    for (var i = 0; i < arr.length; i++) {
                        var o = arr[i]
                        if (o.type === "git") {      // Git status is now part of the GitHub widget
                            if (arr.some(x => x.type === "activity")) continue
                            o.type = "activity"
                        }
                        if (!root.entry(o.type)) continue
                        var sc = root.screenFor(o.screen || ""), f = root.uiScale
                        widgets.append({ wid: String(o.id), wtype: o.type,
                                         wx: root.refit(o.x, o.w, sc.width * f, sc.width),
                                         wy: root.refit(o.y, o.h, sc.height * f, sc.height),
                                         ww: o.w, wh: o.h, wscreen: o.screen || "",
                                         wvar: o.variant || 0, wsrc: o.src || "" })
                    }
                }
            } catch (e) { console.warn("DesktopWidgets: bad desktop-widgets.json, starting empty") }
            root.loaded = true
            root.tuckRev++
            root.refreshFlags()
        }
        onLoadFailed: root.loaded = true
    }
    Timer {
        id: saveTimer
        interval: 400
        onTriggered: {
            var out = []
            for (var i = 0; i < widgets.count; i++) {
                var m = widgets.get(i)
                var sc = root.screenFor(m.wscreen), f = root.uiScale
                out.push({ id: m.wid, type: m.wtype,
                       x: Math.round(root.refit(m.wx, m.ww, sc.width, sc.width * f)),
                       y: Math.round(root.refit(m.wy, m.wh, sc.height, sc.height * f)),
                       w: m.ww, h: m.wh, screen: m.wscreen,
                       variant: m.wvar, src: m.wsrc })
            }
            store.setText(JSON.stringify(out, null, 2))
        }
    }
    function indexOfId(id) {
        for (var i = 0; i < widgets.count; i++) if (widgets.get(i).wid === id) return i
        return -1
    }
    function commit(id, props) {
        var i = indexOfId(id)
        if (i < 0) return
        for (var k in props) widgets.setProperty(i, k, props[k])
        tuckRev++
        saveTimer.restart()
    }
    function addWidget(type, screenName, areaW, areaH) {
        var e = entry(type)
        if (!e) return
        var n = widgets.count % 8
        var x = Math.max(0, Math.round((areaW - e.w) / 2 / 8) * 8 + n * 24)
        var y = Math.max(0, Math.round((areaH - e.h) / 2 / 8) * 8 + n * 24)
        widgets.append({ wid: Date.now().toString(36) + Math.floor(Math.random() * 1000),
                         wtype: type, wx: x, wy: y, ww: e.w, wh: e.h, wscreen: screenName, wvar: 0, wsrc: "" })
        refreshFlags()
        saveTimer.restart()
    }
    // drop a widget with its centre-left corner at (px, py), snapped to the grid and kept on screen
    function addWidgetAt(type, screenName, px, py, areaW, areaH) {
        var e = entry(type)
        if (!e) return
        var x = Math.max(0, Math.min(areaW - e.w, Math.round(px / 8) * 8))
        var y = Math.max(0, Math.min(areaH - e.h, Math.round(py / 8) * 8))
        widgets.append({ wid: Date.now().toString(36) + Math.floor(Math.random() * 1000),
                         wtype: type, wx: x, wy: y, ww: e.w, wh: e.h, wscreen: screenName, wvar: 0, wsrc: "" })
        refreshFlags()
        saveTimer.restart()
    }
    function removeWidget(id) {
        var i = indexOfId(id)
        if (i >= 0) { widgets.remove(i); tuckRev++; refreshFlags(); saveTimer.restart() }
    }

    Component { id: clockC;    ClockWidget {} }
    Component { id: activityC; ActivityWidget {} }
    Component { id: calendarC; CalendarWidget {} }
    Component { id: systemC;   SystemWidget {} }
    Component { id: mediaC;    MediaWidget {} }
    Component { id: visualizerC; VisualizerWidget {} }
    Component { id: batteryC;  BatteryWidget {} }
    Component { id: photoC;    PhotoWidget {} }
    Component { id: stopwatchC; StopwatchWidget {} }
    Component { id: worldC;    WorldClockWidget {} }
    Component { id: dateC;     DateWidget {} }
    Component { id: notesC;    NotesWidget {} }
    Component { id: yearC;     YearWidget {} }
    Component { id: weatherC;  WeatherCard {} }
    Component { id: focusC;    FocusWidget {} }
    function compFor(type) {
        return type === "activity" ? activityC : type === "clock" ? clockC : type === "calendar" ? calendarC
             : type === "system" ? systemC : type === "battery" ? batteryC
             : type === "photo" ? photoC
             : type === "stopwatch" ? stopwatchC : type === "world" ? worldC
             : type === "date" ? dateC : type === "notes" ? notesC
             : type === "year" ? yearC : type === "weather" ? weatherC
             : type === "focus" ? focusC : type === "visualizer" ? visualizerC : mediaC
    }

    // ---- pictures: choose one, keep a copy next to the config ---------------------------------
    property bool pickerOpen: false
    property string pickTarget: ""
    property string pickFolder: "pictures"          // pictures | saved | downloads
    function openPicker(id) { pickTarget = id; pickerOpen = true }
    function setPhoto(id, path) {
        if (!id || !path) return
        if (path.indexOf(savedDir + "/") === 0) { commit(id, { wsrc: path }); return }
        var base = path.split("/").pop()
        var dest = savedDir + "/" + Date.now().toString(36) + "-" + base
        copier.pendingId = id
        copier.pendingDest = dest
        copier.command = ["sh", "-c", "mkdir -p \"$1\" && cp -- \"$2\" \"$3\"", "sh", savedDir, path, dest]
        copier.running = true
    }
    Process {
        id: copier
        property string pendingId: ""
        property string pendingDest: ""
        onExited: (code, status) => { if (code === 0) root.commit(pendingId, { wsrc: pendingDest }) }
    }
    function newestPhoto() {
        for (var i = widgets.count - 1; i >= 0; i--) if (widgets.get(i).wtype === "photo") return widgets.get(i).wid
        return ""
    }

    IpcHandler {
        target: "desktopwidgets"
        function toggleEdit(): void { root.editMode = !root.editMode }
        function edit(): void { root.editMode = true }
        function done(): void { root.editMode = false }
        function add(type: string): void {
            var s = Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
            if (s) root.addWidget(type, s.name, s.width, s.height)
        }
        function reset(): void {
            if (root.confirmClear) root.clearAll()
            else { root.editMode = true; root.confirmClear = true }
        }
        function photo(path: string): void { root.setPhoto(root.newestPhoto(), path) }
    }

    // ---- one window per monitor ----------------------------------------------------
    Variants {
        // two layers per monitor: normal widgets under your windows, hidden-to-corner ones above them
        model: Quickshell.screens.reduce((a, s) => a.concat([{ screen: s, top: false }, { screen: s, top: true }]), [])

        PanelWindow {
            id: win
            required property var modelData
            readonly property var scr: modelData.screen
            readonly property bool isTop: modelData.top
            screen: scr
            visible: !isTop || (root.autoHide && !root.editMode && root.reach(scr, "").n > 0)
            readonly property string shown: root.revealed.startsWith(scr.name + "|") ? root.revealed.split("|")[1] : ""
            // which corner or side the popped-out widget belongs to
            readonly property string corner: {
                root.tuckRev
                var i = shown ? root.indexOfId(shown) : -1
                if (i < 0) return ""
                var m = widgets.get(i)
                return root.cornerOf(m.wx, m.wy, m.ww, m.wh, scr.width, scr.height)
            }
            function rescan() {
                var list = []
                for (var i = 0; i < rep.count; i++) { var c = rep.itemAt(i); if (c && c.mine) list.push(c) }
                myCards = list
            }
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: isTop ? WlrLayer.Top : WlrLayer.Bottom
            WlrLayershell.namespace: "quickshell:desktopwidgets"
            WlrLayershell.keyboardFocus: (root.hasNotes || !!root.placed["activity"]) && !root.covered ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            // widget being dragged out of the tray
            property string ghostType: ""
            property real ghostX: 0
            property real ghostY: 0

            // Cards that belong to this monitor, for the input mask.
            property var myCards: []

            mask: Region {
                item: !root.covered && ((root.editMode && !win.isTop) || (root.pickerOpen && win.myCards.some(c => c.wid === root.pickTarget))) ? area : null
                regions: root.covered ? [] : maskRegions.instances
            }
            Variants {
                id: maskRegions
                model: win.myCards
                // Plain numbers, not `item:`. An item mask is measured with the slide
                // transform applied and not re-measured as the card slides in, which
                // left a popped-out widget visible but not clickable.
                Region {
                    required property var modelData
                    x: modelData.away ? 0 : Math.round(modelData.x)
                    y: modelData.away ? 0 : Math.round(modelData.y)
                    width: modelData.away ? 0 : Math.round(modelData.width)
                    height: modelData.away ? 0 : Math.round(modelData.height)
                }
            }

            Item {
                id: area
                anchors.fill: parent
                opacity: root.covered ? 0 : 1
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Motion.widget(180) } }

                Repeater {
                    model: win.isTop ? ["tl", "tr", "bl", "br"] : []
                    CornerDock {
                        required property string modelData
                        layer.enabled: BarSettings.shadows && visible
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: "#000000"
                            shadowOpacity: Surface.shadowOpacity
                            shadowBlur: BarSettings.shadowSize
                            shadowVerticalOffset: BarSettings.shadowLength
                            autoPaddingEnabled: true
                        }
                        readonly property bool out: win.corner === modelData
                        readonly property string want: out ? win.shown : ""
                        property string heldId: ""
                        onWantChanged: if (want) heldId = want
                        readonly property var ext: heldId ? root.reach(win.scr, modelData, heldId) : ({ x: 0, y: 0, n: 0, x0: 0, y0: 0, x1: 0, y1: 0 })
                        property real gone: out ? 0 : 1
                        Behavior on gone { NumberAnimation { duration: out ? Motion.sheetInMs : Motion.sheetOutMs
                            easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
                        corner: modelData
                        bodyW: ext.x + 14
                        bodyH: ext.y + 14
                        x: corner[1] === "l" ? -width * gone : area.width - width * (1 - gone)
                        y: corner[0] === "t" ? -height * gone : area.height - height * (1 - gone)
                        visible: BarSettings.slide && ext.n > 0 && gone < 1
                        opacity: 1 - gone
                    }
                }

                Repeater {
                    model: win.isTop ? ["t", "b", "l", "r"] : []
                    SideDock {
                        required property string modelData
                        layer.enabled: BarSettings.shadows && visible
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: "#000000"
                            shadowOpacity: Surface.shadowOpacity
                            shadowBlur: BarSettings.shadowSize
                            shadowVerticalOffset: BarSettings.shadowLength
                            autoPaddingEnabled: true
                        }
                        readonly property bool out: win.corner === modelData
                        readonly property string want: out ? win.shown : ""
                        property string heldId: ""
                        onWantChanged: if (want) heldId = want
                        readonly property var ext: heldId ? root.reach(win.scr, modelData, heldId) : ({ x: 0, y: 0, n: 0, x0: 0, y0: 0, x1: 0, y1: 0 })
                        readonly property bool flat: modelData === "t" || modelData === "b"
                        readonly property real depth: (flat ? ext.y : ext.x) + 14
                        readonly property real span: ext.n > 0 ? (flat ? ext.x1 - ext.x0 : ext.y1 - ext.y0) + 28 + 2 * c : 0
                        property real gone: out ? 0 : 1
                        Behavior on gone { NumberAnimation { duration: out ? Motion.sheetInMs : Motion.sheetOutMs
                            easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
                        side: modelData
                        width: flat ? span : depth
                        height: flat ? depth : span
                        x: flat ? ext.x0 - 14 - c : modelData === "l" ? -width * gone : area.width - width * (1 - gone)
                        y: !flat ? ext.y0 - 14 - c : modelData === "t" ? -height * gone : area.height - height * (1 - gone)
                        visible: BarSettings.slide && ext.n > 0 && gone < 1
                        opacity: 1 - gone
                    }
                }

                // Dim the desktop slightly while arranging.
                Rectangle {
                    anchors.fill: parent
                    color: "black"
                    opacity: root.editMode ? 0.28 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Motion.widget(220) } }
                }

                Repeater {
                    id: rep
                    model: widgets

                    M3Card {
                        id: card
                        required property int index
                        required property string wid
                        required property string wtype
                        required property real wx
                        required property real wy
                        required property real ww
                        required property real wh
                        required property string wscreen
                        required property int wvar
                        required property string wsrc

                        readonly property bool hides: cornerName !== "" && root.autoHide && !root.stays[wtype] && !root.editMode
                        readonly property bool mine: (wscreen === "" || wscreen === win.scr.name) && hides === win.isTop
                        readonly property string cornerName: root.cornerOf(x, y, width, height, area.width, area.height)
                        onMineChanged: Qt.callLater(win.rescan)
                        away: hides && win.shown !== wid
                        // leaves diagonally from a corner, straight from a side
                        readonly property var group: root.reach(win.scr, cornerName, wid)
                        awayX: root.dirX(cornerName) * (group.x + 36)
                        awayY: root.dirY(cornerName) * (group.y + 36)
                        visible: mine
                        x: wx; y: wy; width: ww; height: wh
                        editMode: root.editMode
                        bare: wtype === "clock" || wtype === "photo" || wtype === "battery"
                        pickable: wtype === "photo"
                        appearDelay: index * 70
                        z: 1

                        // pressed or typing: nothing hides until you're done
                        readonly property bool inHand: hides && !away
                            && (pressWatch.active || (ld.item !== null && ld.item.typing === true))
                        onInHandChanged: root.inUse += inHand ? 1 : -1
                        readonly property bool held: inHand && pressWatch.active
                        onHeldChanged: root.pressing += held ? 1 : -1
                        Component.onDestruction: { if (inHand) root.inUse--; if (held) root.pressing-- }

                        onDragStarted: z = ++root.zTop
                        onMoved: (nx, ny) => root.commit(wid, { wx: nx, wy: ny })
                        onResized: (nw, nh) => root.commit(wid, { ww: nw, wh: nh })
                        onRemoveRequested: root.removeWidget(wid)
                        onPickRequested: root.openPicker(wid)

                        Loader {
                            id: ld
                            anchors.fill: parent
                            active: card.mine
                            sourceComponent: root.compFor(card.wtype)
                            onLoaded: {
                                if (item.host !== undefined) item.host = card
                                if (item.variant !== undefined) item.variant = card.wvar
                                if (item.src !== undefined) item.src = card.wsrc
                            }
                        }
                        // notices a held button without taking the press from the widget
                        Item {
                            anchors.fill: parent
                            z: 10
                            PointHandler {
                                id: pressWatch
                            }
                        }
                        // keep the widget in sync with the stored values, and save what it changes
                        Binding { target: ld.item; property: "src"; value: card.wsrc
                                  when: ld.item !== null && ld.item.src !== undefined }
                        Connections {
                            target: ld.item
                            ignoreUnknownSignals: true
                            function onVariantEdited(v) { root.commit(card.wid, { wvar: v }) }
                            function onPickRequested() { root.openPicker(card.wid) }
                            function onSrcEdited(s) { root.commit(card.wid, { wsrc: s }) }
                        }
                    }

                    onItemAdded: Qt.callLater(win.rescan)
                    onItemRemoved: Qt.callLater(win.rescan)
                }

                // ---- edit-mode chrome: "Done" pill on top, widget tray at the bottom ----
                Rectangle {
                    id: topBar
                    z: 100000
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: root.editMode ? 72 : 24 }
                    Behavior on anchors.topMargin { NumberAnimation { duration: Motion.widget(520)
                        easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spring } }
                    width: topRow.width + 32; height: 52; radius: Theme.r(26)
                    color: M3.surfaceContainerHigh
                    opacity: root.editMode ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Motion.widget(200) } }
                    Row {
                        id: topRow
                        anchors.centerIn: parent
                        spacing: 14
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Drag to move  -  corner to resize"
                            font.family: M3.font; font.pixelSize: 13; color: M3.surfaceVariantText
                        }
                        Rectangle {
                            id: widgetsBtn
                            anchors.verticalCenter: parent.verticalCenter
                            width: 112; height: 36; radius: Theme.r(18)
                            color: root.trayOpen ? M3.primaryContainer : M3.surfaceContainer
                            Text {
                                anchors.centerIn: parent
                                text: "Widgets" + (root.trayOpen ? "  \u25b4" : "  \u25be")
                                font.family: M3.font; font.pixelSize: 13; font.weight: Font.Medium
                                color: M3.surfaceText
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: { root.hideMenu = false; root.trayOpen = !root.trayOpen } }
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 150; height: 36; radius: Theme.r(18)
                            color: root.autoHide ? M3.primaryContainer : M3.surfaceContainer
                            Behavior on color { ColorAnimation { duration: Motion.widget(140) } }
                            Text {
                                anchors.centerIn: parent
                                text: (root.autoHide ? "Auto-hide on" : "Auto-hide off") + (root.hideMenu ? "  \u25b4" : "  \u25be")
                                font.family: M3.font; font.pixelSize: 13; font.weight: Font.Medium
                                color: M3.surfaceText
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.trayOpen = false; root.hideMenu = !root.hideMenu } }
                        }
                        Rectangle {
                            id: clearBtn
                            anchors.verticalCenter: parent.verticalCenter
                            width: root.confirmClear ? 124 : 100; height: 36; radius: Theme.r(18)
                            color: root.confirmClear ? M3.error
                                 : (clearArea.containsMouse ? M3.primaryContainer : M3.surfaceContainer)
                            Behavior on color { ColorAnimation { duration: Motion.widget(140) } }
                            Behavior on width { NumberAnimation { duration: Motion.widget(200)
                                easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
                            scale: clearArea.pressed ? 0.9 : (clearArea.containsMouse ? 1.06 : 1)
                            Behavior on scale { NumberAnimation { duration: Motion.widget(260)
                                easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spring } }
                            Text {
                                anchors.centerIn: parent
                                text: root.confirmClear ? "Tap to confirm" : "Remove all"
                                font.family: M3.font; font.pixelSize: 13; font.weight: Font.Medium
                                color: root.confirmClear ? M3.errorText : M3.surfaceText
                            }
                            Timer { running: root.confirmClear; interval: 3000; onTriggered: root.confirmClear = false }
                            MouseArea {
                                id: clearArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { if (root.confirmClear) root.clearAll(); else root.confirmClear = true }
                            }
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 76; height: 36; radius: Theme.r(18)
                            color: M3.primary
                            scale: doneArea.pressed ? 0.86 : (doneArea.containsMouse ? 1.1 : 1)
                            Behavior on scale { NumberAnimation { duration: Motion.widget(280)
                                easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spring } }
                            Text {
                                anchors.centerIn: parent
                                text: "Done"
                                font.family: M3.font; font.pixelSize: 13; font.weight: Font.Medium
                                color: M3.primaryText
                            }
                            MouseArea {
                                id: doneArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.editMode = false
                            }
                        }
                    }
                }

                // checklist of widgets: tick to add, untick to remove, drag a row to place it
                Rectangle {
                    id: tray
                    z: 100000
                    // drops down under the Widgets button
                    anchors { top: topBar.bottom; topMargin: M3.space2 }
                    x: Math.max(12, Math.min(parent.width - width - 12,
                                             topBar.x + topRow.x + widgetsBtn.x + (widgetsBtn.width - width) / 2))
                    scale: root.trayOpen ? 1 : 0.94
                    transformOrigin: Item.Top
                    Behavior on scale { NumberAnimation { duration: Motion.widget(220); easing.type: Easing.OutCubic } }
                    width: 260
                    height: Math.min(parent.height - y - 24, heading.height + trayList.implicitHeight + 3 * M3.space3)
                    radius: M3.cornerXL
                    color: M3.surfaceContainerHigh
                    opacity: root.editMode && root.trayOpen ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Motion.widget(200) } }
                    MouseArea { anchors.fill: parent }   // swallow clicks
                    property string confirm: ""          // notes and photos ask before removing
                    Timer { running: tray.confirm !== ""; interval: 3000; onTriggered: tray.confirm = "" }

                    Text {
                        id: heading
                        x: M3.space5; y: M3.space3; height: 32; verticalAlignment: Text.AlignVCenter
                        text: "Widgets"
                        font.family: M3.font; font.pixelSize: M3.titleSize; font.weight: M3.weightMedium; color: M3.surfaceText
                    }
                    Flickable {
                        id: trayScroll
                        anchors { left: parent.left; right: parent.right; top: heading.bottom; bottom: parent.bottom
                                  margins: M3.space2; bottomMargin: M3.space3 }
                        clip: true
                        contentHeight: trayList.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        interactive: false          // rows own the drag; wheel and touchpad scroll
                        WheelHandler {
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            onWheel: event => trayScroll.contentY = Math.max(0, Math.min(
                                trayScroll.contentHeight - trayScroll.height, trayScroll.contentY - event.angleDelta.y / 2))
                        }
                        Column {
                            id: trayList
                            width: parent.width
                            spacing: 2
                            Repeater {
                                model: root.catalog
                                Rectangle {
                                    id: chip
                                    required property var modelData
                                    readonly property bool on: !!root.placed[modelData.type]
                                    readonly property bool asking: tray.confirm === modelData.type
                                    width: trayList.width; height: 40; radius: M3.cornerM
                                    color: chipArea.containsMouse ? M3.primaryContainer : "transparent"
                                    Behavior on color { ColorAnimation { duration: Motion.widget(120) } }
                                    Rectangle {
                                        id: box
                                        x: M3.space3; anchors.verticalCenter: parent.verticalCenter
                                        width: 18; height: 18; radius: Theme.r(6)
                                        color: chip.on ? M3.primary : "transparent"
                                        border.width: chip.on ? 0 : 2; border.color: M3.outline
                                        Text { anchors.centerIn: parent; visible: chip.on; text: "\uf00c"
                                               font.family: M3.font; font.pixelSize: 11; color: M3.primaryText }
                                    }
                                    Text {
                                        id: glyph
                                        anchors { left: box.right; leftMargin: M3.space3; verticalCenter: parent.verticalCenter }
                                        width: 20; horizontalAlignment: Text.AlignHCenter
                                        text: chip.modelData.type === "activity" ? "" : chip.modelData.glyph
                                        font.family: M3.font; font.pixelSize: 14; color: M3.primary
                                        LineIcon { anchors.centerIn: parent; visible: chip.modelData.type === "activity"
                                                   name: "ui/git-branch"; size: 15; color: M3.primary }
                                    }
                                    Text {
                                        anchors { left: glyph.right; leftMargin: M3.space2; verticalCenter: parent.verticalCenter }
                                        text: chip.asking ? "Click again to remove" : chip.modelData.label
                                        font.family: M3.font; font.pixelSize: M3.bodySmallSize
                                        color: chip.asking ? M3.error : M3.surfaceText
                                    }
                                    MouseArea {
                                        id: chipArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        property real sx: 0
                                        property real sy: 0
                                        property bool dragging: false
                                        onPressed: m => {
                                            var p = mapToItem(area, m.x, m.y)
                                            sx = p.x; sy = p.y; dragging = false
                                        }
                                        onPositionChanged: m => {
                                            if (!pressed) return
                                            var p = mapToItem(area, m.x, m.y)
                                            if (!dragging && Math.abs(p.x - sx) + Math.abs(p.y - sy) > 14) dragging = true
                                            if (dragging) { win.ghostType = chip.modelData.type; win.ghostX = p.x; win.ghostY = p.y }
                                        }
                                        onReleased: m => {
                                            var p = mapToItem(area, m.x, m.y)
                                            var type = chip.modelData.type
                                            win.ghostType = ""
                                            if (dragging)
                                                root.addWidgetAt(type, win.scr.name, p.x - chip.modelData.w / 2,
                                                                 p.y - chip.modelData.h / 2, area.width, area.height)
                                            else if (!chip.on)
                                                root.addWidget(type, win.scr.name, area.width, area.height)
                                            else if ((type === "notes" || type === "photo") && !chip.asking)
                                                tray.confirm = type
                                            else { root.removeType(type); tray.confirm = "" }
                                            dragging = false
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Auto-hide menu: one master switch, then one per widget on the desktop
                Rectangle {
                    id: hidePanel
                    z: 100003
                    anchors { top: topBar.bottom; topMargin: M3.space2; horizontalCenter: topBar.horizontalCenter }
                    width: 280
                    height: Math.min(parent.height - y - 24, hideList.implicitHeight + 2 * M3.space3)
                    radius: M3.cornerXL
                    color: M3.surfaceContainerHigh
                    border.width: 1; border.color: M3.outlineVariant
                    opacity: root.editMode && root.hideMenu ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Motion.widget(180) } }
                    MouseArea { anchors.fill: parent }   // swallow clicks

                    Flickable {
                        anchors { fill: parent; margins: M3.space3 }
                        clip: true
                        contentHeight: hideList.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        Column {
                            id: hideList
                            width: parent.width
                            spacing: 2
                            Item {
                                width: parent.width; height: 40
                                Text { x: M3.space2; anchors.verticalCenter: parent.verticalCenter; text: "Auto-hide"
                                       font.family: M3.font; font.pixelSize: M3.titleSize; font.weight: M3.weightMedium; color: M3.surfaceText }
                                SettingsSwitch { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                                 checked: root.autoHide; onToggled: root.toggleAutoHide() }
                            }
                            Repeater {
                                model: root.catalog.filter(c => root.placed[c.type])
                                Item {
                                    id: hideRow
                                    required property var modelData
                                    width: hideList.width; height: 36
                                    opacity: root.autoHide ? 1 : M3.stateDisabled
                                    Text { x: M3.space2; anchors.verticalCenter: parent.verticalCenter
                                           text: hideRow.modelData.label
                                           font.family: M3.font; font.pixelSize: M3.bodySmallSize; color: M3.surfaceText }
                                    SettingsSwitch {
                                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        scale: 0.8
                                        enabled: root.autoHide
                                        opacity: 1
                                        checked: !root.stays[hideRow.modelData.type]
                                        onToggled: root.toggleHides(hideRow.modelData.type)
                                    }
                                }
                            }
                            Text {
                                width: parent.width - 2 * M3.space2; x: M3.space2; topPadding: M3.space2
                                wrapMode: Text.WordWrap
                                text: "Only widgets near a screen edge can hide."
                                font.family: M3.font; font.pixelSize: M3.microSize; color: M3.surfaceVariantText
                            }
                        }
                    }
                }

                // ---- preview of a widget being dragged out of the tray ----------------------------
                Rectangle {
                    id: ghost
                    readonly property var ge: root.entry(win.ghostType)
                    z: 100002
                    visible: win.ghostType !== "" && ge !== null
                    width: ge ? ge.w : 0; height: ge ? ge.h : 0
                    x: win.ghostX - width / 2; y: win.ghostY - height / 2
                    radius: NothingStyle.corner
                    color: NothingStyle.a(M3.primary, 0.18)
                    border.width: Preferences.bw(2); border.color: M3.primary
                    Text {
                        anchors.centerIn: parent
                        text: ghost.ge ? ghost.ge.glyph + "  " + ghost.ge.label : ""
                        font.family: M3.font; font.pixelSize: 18; color: M3.primary
                    }
                }

                // ---- picture picker (photo widget) ------------------------------------------------
                Item {
                    id: picker
                    z: 100001
                    anchors.fill: parent
                    readonly property bool here: {
                        for (var i = 0; i < win.myCards.length; i++)
                            if (win.myCards[i].wid === root.pickTarget) return true
                        return false
                    }
                    visible: opacity > 0
                    opacity: root.pickerOpen && here ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.widget(180) } }

                    Rectangle {
                        anchors.fill: parent
                        color: "black"; opacity: 0.45
                        MouseArea { anchors.fill: parent; onClicked: root.pickerOpen = false }
                    }
                    Rectangle {
                        id: panel
                        anchors.centerIn: parent
                        width: Math.min(680, parent.width - 80); height: Math.min(470, parent.height - 80)
                        radius: M3.cornerXL
                        color: M3.surfaceContainerHigh
                        scale: picker.opacity > 0.5 ? 1 : 0.88
                        Behavior on scale { NumberAnimation { duration: Motion.widget(520)
                            easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spring } }
                        MouseArea { anchors.fill: parent }   // swallow clicks

                        Row {
                            id: tabs
                            x: 20; y: 18
                            spacing: 8
                            Repeater {
                                model: [ { k: "pictures", l: "Pictures" }, { k: "saved", l: "Saved" },
                                         { k: "downloads", l: "Downloads" } ]
                                Rectangle {
                                    id: tab
                                    required property var modelData
                                    readonly property bool on: root.pickFolder === modelData.k
                                    width: tl.width + 28; height: 34; radius: Theme.r(17)
                                    color: on ? M3.primary : (tabArea.containsMouse ? M3.primaryContainer : M3.surfaceContainer)
                                    scale: tabArea.pressed ? 0.88 : (tabArea.containsMouse ? 1.08 : 1)
                                    Behavior on scale { NumberAnimation { duration: Motion.widget(260)
                                        easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spring } }
                                    Behavior on color { ColorAnimation { duration: Motion.widget(140) } }
                                    Text {
                                        id: tl
                                        anchors.centerIn: parent
                                        text: tab.modelData.l
                                        font.family: M3.font; font.pixelSize: 13
                                        color: tab.on ? M3.primaryText : M3.surfaceText
                                    }
                                    MouseArea {
                                        id: tabArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.pickFolder = tab.modelData.k
                                    }
                                }
                            }
                        }
                        Rectangle {
                            id: closeBtn
                            anchors { top: parent.top; right: parent.right; topMargin: 18; rightMargin: 20 }
                            width: 34; height: 34; radius: Theme.r(17)
                            color: closeArea.containsMouse ? M3.error : M3.surfaceContainer
                            scale: closeArea.pressed ? 0.8 : (closeArea.containsMouse ? 1.15 : 1)
                            Behavior on scale { NumberAnimation { duration: Motion.widget(260)
                                easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spring } }
                            Text { anchors.centerIn: parent; text: "\uf00d"; font.family: M3.font; font.pixelSize: 13
                                   color: closeArea.containsMouse ? M3.errorText : M3.surfaceText }
                            MouseArea { id: closeArea; anchors.fill: parent; hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor; onClicked: root.pickerOpen = false }
                        }

                        FolderListModel {
                            id: folderModel
                            folder: "file://" + (root.pickFolder === "saved" ? root.savedDir
                                  : root.pickFolder === "downloads" ? root.home + "/Downloads"
                                  : root.home + "/Pictures")
                            nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.gif", "*.bmp",
                                          "*.PNG", "*.JPG", "*.JPEG", "*.WEBP"]
                            showDirs: false
                            sortField: FolderListModel.Time
                        }

                        GridView {
                            id: gallery
                            anchors { left: parent.left; right: parent.right; top: tabs.bottom; bottom: parent.bottom
                                      margins: 20; topMargin: 16 }
                            clip: true
                            cellWidth: Math.floor(width / 4); cellHeight: cellWidth
                            model: folderModel
                            delegate: Item {
                                id: th
                                required property string filePath
                                required property int index
                                width: gallery.cellWidth; height: gallery.cellHeight
                                Rectangle {
                                    anchors { fill: parent; margins: 5 }
                                    radius: M3.cornerM
                                    color: M3.surfaceContainer
                                    scale: thArea.pressed ? 0.9 : (thArea.containsMouse ? 1.07 : 1)
                                    z: thArea.containsMouse ? 2 : 0
                                    Behavior on scale { NumberAnimation { duration: Motion.widget(280)
                                        easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spring } }
                                    Image {
                                        anchors.fill: parent
                                        source: "file://" + th.filePath
                                        sourceSize.width: 200; sourceSize.height: 200
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        opacity: status === Image.Ready ? 1 : 0
                                        Behavior on opacity { NumberAnimation { duration: Motion.widget(240) } }
                                    }
                                    MouseArea {
                                        id: thArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: { root.setPhoto(root.pickTarget, th.filePath); root.pickerOpen = false }
                                    }
                                }
                            }
                        }
                        Text {
                            anchors.centerIn: gallery
                            visible: gallery.count === 0
                            text: root.pickFolder === "saved" ? "Nothing saved yet - pick a picture from Pictures"
                                                              : "No pictures in this folder"
                            font.family: M3.font; font.pixelSize: 13; color: M3.surfaceVariantText
                        }
                    }
                }
            }
        }
    }
}
