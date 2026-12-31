// WallpaperPicker.qml - ilyamiro coverflow (parallelogram / skew cards),
// floating transparent over the desktop.
//
// Same look as the original: same 720x406 parallelogram cards, skew, spacing,
// scale fall-off, opacity and layout. Only the motion changed:
//
//  • Scrolling no longer goes through ListView's highlight mover (which
//    stutters and restarts on every key repeat). One fractional `pos`
//    (the index under the centre) drives every card, and it glides on an
//    ease-out-quint curve that retargets smoothly from wherever it is, so
//    holding an arrow key or spinning the wheel is one continuous glide.
//    Each card is a pure function of d = index - pos: zero relayout.
//  • Open: fades in with a soft rise (0.98 -> 1). Close: quick fade out.
//
// Added:
//  • Drag to scrub the cards 1:1, release to fling with your swipe speed.
//  • Touchpad scrolling is accumulated (one swipe ≠ 20 wallpapers).
//  • Thumbnails fade in as they decode instead of popping.
//  • Up/Down also move, Home/End jump to the first/last wallpaper.
//  • Three small dots under every card: the primary / secondary / tertiary
//    colours matugen (scheme-vibrant, dark) would give your theme.
//
// The cards do NOT read the original wallpapers but the 500 px thumbnails that
// scripts/wall-thumbs.sh keeps in ~/.cache/wallpaper-thumbs: decoding the
// originals (up to 6 MB) to paint a small card cost ~12x more.
// Each thumbnail keeps the full name of the original plus ".jpg", so the real
// path is recovered by dropping that suffix (see originalOf).
//
// Contract kept: GlobalShortcut "wallpaper", IPC target "wallpaper" and
// wallpaper-next.sh.
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import QtQuick.Effects
import Qt.labs.folderlistmodel
import "../core"
import "../core/WallpaperPickerState.js" as WallpaperPickerState
import "../components"
import "../bar"
import "../panels"
import "../focus"
import "../widgets"
import "../stage"
import "../lock"

Scope {
    id: root

    PanelFlag { name: "wallpaper"; open: root.open }
    property bool open: false
    readonly property string home: Quickshell.env("HOME")
    readonly property string wallsDir:  home + "/Pictures/wallpapers"
    readonly property string thumbsDir: home + "/.cache/wallpaper-thumbs"

    // The last wallpaper, as saved by wallpaper-next.sh. The picker opens on it.
    property string activeWallpaperPath: ""
    // Stop moving the carousel by itself once the user has moved it.
    property bool userNavigated: false

    // "anime-9o9yw1.jpg.jpg" -> "~/Pictures/wallpapers/anime-9o9yw1.jpg"
    function originalOf(thumbName) { return root.wallsDir + "/" + String(thumbName).replace(/\.jpg$/, "") }
    function isActiveWallpaper(thumbName) {
        return WallpaperPickerState.matches(root.activeWallpaperPath, root.originalOf(thumbName))
    }
    function activeDisplayIndex() {
        const candidates = []
        for (let i = 0; i < displayModel.count; i++)
            candidates.push(root.originalOf(displayModel.get(i, "fileName")))
        return WallpaperPickerState.findSelectionIndex(root.activeWallpaperPath, candidates)
    }
    function restoreCurrentWallpaperSelection() {
        if (root.userNavigated) return
        const index = root.activeDisplayIndex()
        if (index >= 0) carousel.restore(index)
    }
    // Which of the three dots (0 primary, 1 secondary, 2 tertiary) the person
    // chose as the theme colour for the centred card; -1 = automatic
    // (matugen's own pick from the image, as before).
    property int pickedDot: -1
    function togglePick(i) { root.pickedDot = (root.pickedDot === i) ? -1 : i }

    // In a named colour preset, show only wallpapers whose extracted dark and
    // accent colours are close to that preset. Wallpaper mode deliberately
    // disables this filter and restores the complete wallpaper collection.
    ListModel { id: displayModel }
    function colourDistance(a, b) {
        if (!a || !b) return 1
        const ca = Qt.color(a), cb = Qt.color(b)
        const dr = ca.r - cb.r, dg = ca.g - cb.g, db = ca.b - cb.b
        return Math.sqrt((dr * dr + dg * dg + db * db) / 3)
    }
    function rebuildDisplayModel() {
        const preset = Theme.presets && Theme.preset ? Theme.presets[Theme.preset] : null
        const filtering = Theme.mode !== "wallpaper" && !!preset && !!preset.bg && !!preset.onWallAccent
        const matches = []
        for (let i = 0; i < wallModel.count; i++) {
            const name = wallModel.get(i, "fileName")
            const cols = root.dotCache[name] || []
            if (!filtering || cols.length !== 3) {
                if (!filtering) matches.push(i)
                continue
            }
            const darkScore = root.colourDistance(cols[0], preset.bg)
            const accentScore = root.colourDistance(cols[1], preset.onWallAccent)
            // Both the overall dark tone and the identifying accent must fit.
            if (darkScore < 0.30 && accentScore < 0.34) matches.push(i)
        }
        // A named colour preset may filter out the wallpaper already on the
        // desktop. Keep that active item visible so the picker can still reopen
        // on the actual selection rather than silently jumping to another one.
        if (root.activeWallpaperPath) {
            for (let i = 0; i < wallModel.count; i++) {
                if (root.isActiveWallpaper(wallModel.get(i, "fileName"))) {
                    if (matches.indexOf(i) < 0) matches.push(i)
                    matches.sort((a, b) => a - b)   // keep its usual place
                    break
                }
            }
        }

        let same = displayModel.count === matches.length
        for (let j = 0; same && j < matches.length; j++)
            same = displayModel.get(j).fileName === wallModel.get(matches[j], "fileName")
        if (same) { root.restoreCurrentWallpaperSelection(); return }

        displayModel.clear()
        for (let j = 0; j < matches.length; j++) {
            const i = matches[j]
            displayModel.append({
                fileName: wallModel.get(i, "fileName"),
                fileUrl: wallModel.get(i, "fileUrl")
            })
        }
        root.restoreCurrentWallpaperSelection()
    }

    Connections {
        target: Theme
        function onModeChanged() { root.rebuildDisplayModel() }
        function onPresetChanged() { root.rebuildDisplayModel() }
        function onPresetsChanged() { root.rebuildDisplayModel() }
    }

    function apply(thumbName, dot) {
        const cols = root.dotCache[thumbName]
        // Persist the selected source wallpaper before delegating to the
        // existing transition script. The wrapper updates both state files
        // atomically and forwards the original arguments unchanged.
        const cmd = ["bash", Quickshell.shellDir + "/scripts/wallpaper-picker-apply.sh", root.originalOf(thumbName)]
        // 1 dark -> dark mode, 2 accent -> smart mode, 3 light -> light mode
        if (dot >= 0 && cols && cols[dot]) cmd.push(String(cols[dot]).slice(0, 7), ["dark", "accent", "light"][dot])
        Quickshell.execDetached(cmd)
        root.activeWallpaperPath = root.originalOf(thumbName)
        root.open = false
    }

    // Plays nicely with the morphing panels: opening the picker closes any
    // open panel, and opening a panel closes the picker.
    onOpenChanged: if (open) PanelSwitcher.closeAll()
    Connections {
        target: PanelSwitcher
        function onActiveChanged() { if (PanelSwitcher.active !== "" && root.open) root.open = false }
    }

    // Refreshes the thumbnail cache: when the shell starts and every time the
    // picker opens. Warm it takes ~30 ms (it only checks dates).
    Process {
        id: thumbsProc
        command: ["bash", root.home + "/.config/quickshell/scripts/wall-thumbs.sh"]
        onExited: {
            // If the cache did not exist yet, the model's watcher never sees it
            // being born and it has to be re-pointed by hand once.
            if (wallModel.count === 0) { wallModel.folder = ""; wallModel.folder = "file://" + root.thumbsDir }
            colorsFile.reload()
            root.rebuildDisplayModel()
        }
    }
    function refreshThumbs() { thumbsProc.running = false; thumbsProc.running = true }
    Component.onCompleted: { root.refreshThumbs(); root.rebuildDisplayModel() }

    FileView {
        id: currentFile
        path: root.home + "/.local/state/hypr-wallpaper/current"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root.activeWallpaperPath = text().trim()
            if (!root.open) root.userNavigated = false
            root.rebuildDisplayModel()
        }
    }

    // ── Wallpaper colours ───────────────────────────────────────────────────
    // wall-thumbs.sh writes colors.json next to the thumbnails: for each one
    // its dark / accent / light colour (read with ImageMagick, no matugen
    // needed). The colour line under the centred card shows them.
    property var dotCache: ({})               // thumbName -> ["#dark", "#accent", "#light"]
    property int dotRev: 0                    // bumped whenever the file is re-read

    FileView {
        id: colorsFile
        path: root.thumbsDir + "/colors.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const obj = JSON.parse(colorsFile.text())
                const m = {}
                for (const k in obj) if (obj[k] && obj[k].c && obj[k].c.length === 3) m[k] = obj[k].c
                root.dotCache = m
                root.dotRev++
                root.rebuildDisplayModel()
            } catch (e) {}
        }
        onLoadFailed: {}
    }

    IpcHandler {
        target: "wallpaper"
        function toggle(): void { root.open = !root.open }
        function open(): void { root.open = true }
        function close(): void { root.open = false }
    }

    GlobalShortcut { name: "wallpaper"; description: "Wallpaper picker"; onPressed: root.open = !root.open }
    HyprlandFocusGrab { windows: [win]; active: root.open; onCleared: root.open = false }

    FolderListModel {
        id: wallModel
        folder: "file://" + root.thumbsDir
        nameFilters: ["*.jpg"]
        showDirs: false
        sortField: FolderListModel.Name
        onCountChanged: root.rebuildDisplayModel()
    }

    PanelWindow {
        id: win
        // Only on the screen you are looking at, not always on the first one.
        screen: ShellState.focusedScreen
        // Mapped until the fade-out finishes, so the closing animation is seen
        // (the no_anim in hyprland.lua relies on this stage fading by itself).
        visible: root.open || stage.reveal > 0
        anchors { top: true; bottom: true; left: true; right: true }
        exclusiveZone: 0
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        // Exclusive only while it is open: during the fade-out the window is
        // still mapped and must not hold on to anything.
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        // Without a namespace no layerrule is possible.
        WlrLayershell.namespace: "quickshell:wallpaper"

        Item {
            id: stage
            anchors.fill: parent
            focus: true

            // 0 = hidden, 1 = open. Separate in/out animations so each
            // direction always gets its own curve and duration.
            property real reveal: 0
            property bool entering: false
            opacity: entering ? Math.min(1, reveal * 1.4) : reveal
            scale: entering ? 0.98 + 0.02 * reveal : 1

            NumberAnimation {
                id: revealOut
                target: stage; property: "reveal"; to: 0
                duration: Motion.panel(160)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.3, 0.0, 0.8, 0.15, 1, 1]      // emphasized accelerate
                // Line up on the last wallpaper now, ready for the next open.
                onFinished: {
                    root.userNavigated = false
                    root.restoreCurrentWallpaperSelection()
                }
            }

            // Every thumbnail stays decoded here, so no card has to load on screen.
            // Same source and sourceSize as the cards, so they share Qt's image cache.
            Repeater {
                id: preload
                model: displayModel
                Image {
                    visible: false
                    asynchronous: true; cache: true
                    source: model.fileUrl
                    sourceSize: Qt.size(carousel.imgW, carousel.ih)
                }
            }
            Connections {
                target: root
                function onOpenChanged() {
                    if (root.open) {
                        stage.entering = true
                        root.pickedDot = -1
                        root.userNavigated = false
                        root.restoreCurrentWallpaperSelection()
                        carousel.slideIn()
                        currentFile.reload()
                        revealOut.stop()
                        stage.reveal = 1          // everything at once, no waiting on an animation
                        stage.forceActiveFocus()
                        root.refreshThumbs()
                    } else {
                        stage.entering = false
                        revealOut.restart()
                    }
                }
            }

            Keys.onEscapePressed: root.open = false
            Keys.onLeftPressed:   carousel.step(-1)
            Keys.onRightPressed:  carousel.step(1)
            Keys.onUpPressed:     carousel.step(-1)
            Keys.onDownPressed:   carousel.step(1)
            Keys.onReturnPressed: carousel.applyCurrent()
            Keys.onEnterPressed:  carousel.applyCurrent()
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_Space) { carousel.settle(); e.accepted = true }
                else if (e.key === Qt.Key_1) { root.togglePick(0); e.accepted = true }
                else if (e.key === Qt.Key_2) { root.togglePick(1); e.accepted = true }
                else if (e.key === Qt.Key_3) { root.togglePick(2); e.accepted = true }
                else if (e.key === Qt.Key_0) { root.pickedDot = -1; e.accepted = true }
                else if (e.key === Qt.Key_Home) { carousel.go(0); e.accepted = true }
                else if (e.key === Qt.Key_End) { carousel.go(carousel.count - 1); e.accepted = true }
            }

            // Mouse wheel: one notch = one wallpaper (as before). Touchpad: the
            // small deltas are summed, so a swipe doesn't fire 20 steps.
            WheelHandler {
                property real acc: 0
                onWheel: (e) => {
                    const dl = Math.abs(e.angleDelta.x) > Math.abs(e.angleDelta.y) ? e.angleDelta.x : e.angleDelta.y
                    acc += dl
                    while (acc >= 120)  { carousel.step(-1); acc -= 120 }
                    while (acc <= -120) { carousel.step(1);  acc += 120 }
                }
            }

            // Drag to scrub, fling on release.
            DragHandler {
                id: drag
                target: null
                yAxis.enabled: false
                property real startPos: 0
                onActiveChanged: {
                    if (active) {
                        root.userNavigated = true
                        spring.stop()
                        startPos = carousel.pos
                    } else {
                        // the spring takes over at the speed your hand was moving
                        const v = -centroid.velocity.x / carousel.slotW
                        carousel.vel = v
                        carousel.go(Math.round(carousel.pos + v * 0.18))
                    }
                }
                onActiveTranslationChanged: {
                    if (!active) return
                    carousel.pos = Math.max(-0.4, Math.min(carousel.count - 0.6,
                        startPos - activeTranslation.x / carousel.slotW))
                }
            }

            // NO BACKGROUND: the picker floats transparent over the desktop (no
            // blurred wallpaper and no veil). A click on an empty area closes it
            // (a drag never counts as a click).
            MouseArea { anchors.fill: parent; z: -1; onClicked: root.open = false }

            // ----- ilyamiro coverflow (parallelogram / skew cards) -----
            Item {
                id: carousel
                transform: Scale {
                    readonly property var b: PanelSwitcher.originFor("bar")
                    origin.x: b ? b.x + b.w / 2 - carousel.x : carousel.width / 2
                    origin.y: b ? b.y + b.h / 2 - carousel.y : carousel.height / 2
                    xScale: 0.08 + 0.92 * Math.min(1, stage.reveal)
                    yScale: xScale
                }
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; verticalCenterOffset: 12 }
                height: 560
                property real iw: 720                            // base width of the hero (fixed)
                property real ih: 406                            // base height of the hero (~16:9, fixed)
                // Corners follow Settings > shape. Sharp keeps the original slanted cards;
                // every other shape stands them upright with the shell's panel radius.
                property real skew: Theme.shapeScale > 0 ? 0 : -0.35
                Behavior on skew { NumberAnimation { duration: Motion.panel(420); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
                readonly property real corner: Theme.r(28)
                readonly property real squircle: 1                // G2 corners
                property real bw: 3
                property real slotW: 360                         // FIXED scroll step
                property real sideBase: 0.56                     // scale of the 1st neighbour
                readonly property real imgW: iw + ih * Math.abs(skew) + 12

                readonly property int count: displayModel.count
                property int currentIndex: 0
                property real pos: 0                             // fractional index under the centre

                // The smoothness: a critically damped spring, stepped once per frame.
                // Unlike a fixed-length curve it keeps its speed when the target moves,
                // so held keys, wheel notches and flings join into one motion.
                property real target: 0
                property real vel: 0                             // cards per second
                function jump(t) { spring.stop(); vel = 0; target = t; pos = t }
                function glideTo(t) {
                    target = t
                    if (Motion.panel(420) <= 1) jump(t)
                    else spring.start()
                }
                FrameAnimation {
                    id: spring
                    onTriggered: {
                        const dt = Math.min(0.05, frameTime)
                        const w = 4500 / Math.max(1, Motion.panel(420))       // stiffness, follows the speed setting
                        const x = carousel.pos - carousel.target
                        const k = (carousel.vel + w * x) * dt
                        const decay = Math.exp(-w * dt)
                        const nx = (x + k) * decay
                        carousel.vel = (carousel.vel - w * k) * decay
                        if (Math.abs(nx) < 0.002 && Math.abs(carousel.vel) < 0.03) carousel.jump(carousel.target)
                        else carousel.pos = carousel.target + nx
                    }
                }

                function go(i, userAction) {
                    if (count <= 0) return
                    if (userAction !== false) {
                        root.userNavigated = true
                    }
                    intro = false
                    currentIndex = Math.max(0, Math.min(count - 1, i))
                    glideTo(currentIndex)
                }
                // Opening the picker is a restore, not a navigation action:
                // jump directly to the applied wallpaper without gliding past
                // other thumbnails from the last browsing session.
                function restore(i) {
                    if (count <= 0) return
                    const to = Math.max(0, Math.min(count - 1, i))
                    // Already there, or sliding there: don't cut the slide short.
                    if (currentIndex === to) return
                    intro = false
                    currentIndex = to
                    jump(to)
                }
                function step(n) { go(currentIndex + n) }
                // Opening movement: start one card to a random side, then glide back.
                property bool intro: false       // true until the user moves
                function slideIn() {
                    if (count < 2) return
                    let side = Math.random() < 0.5 ? -1 : 1
                    // The first and last cards only have a neighbour on one side.
                    if (currentIndex + side < 0 || currentIndex + side > count - 1) side = -side
                    jump(currentIndex + side)
                    intro = true
                    glideTo(currentIndex)
                }
                // Stop the glide where it is: lock onto the card nearest the centre.
                function settle() {
                    if (count <= 0) return
                    // Enter during the opening slide means the wallpaper it is heading to.
                    const i = intro ? currentIndex : Math.max(0, Math.min(count - 1, Math.round(pos)))
                    const keep = root.pickedDot                  // a colour picked while gliding survives
                    currentIndex = i
                    jump(i)
                    root.pickedDot = keep
                }
                function applyCurrent() {
                    settle()                                     // apply what is under the centre NOW
                    if (currentIndex < 0 || currentIndex >= displayModel.count) return
                    const entry = displayModel.get(currentIndex)
                    if (!entry || !entry.fileName) return
                    root.apply(String(entry.fileName), root.pickedDot)
                }
                onCountChanged: if (count > 0 && currentIndex > count - 1) go(count - 1, false)
                // The centred card's dots are read first.
                onCurrentIndexChanged: {
                    root.pickedDot = -1          // the choice belongs to the card it was made on
                }

                // the rounded shape every card's picture is cut to (one, shared)
                G2Rect {
                    id: cut
                    width: carousel.iw - 2 * carousel.bw
                    height: carousel.ih - 2 * carousel.bw
                    radius: Math.max(0, carousel.corner - carousel.bw)
                    smoothing: carousel.squircle
                    visible: false
                    layer.enabled: carousel.corner > 0
                }

                Repeater {
                    model: displayModel
                    delegate: Item {
                        id: slot
                        readonly property int idx: index
                        readonly property url src: model.fileUrl
                        readonly property string thumbName: model.fileName
                        width: carousel.slotW
                        height: carousel.height
                        x: (carousel.width - width) / 2 + d * carousel.slotW
                        // continuous distance to the centre of the viewport, in slots.
                        readonly property real d: idx - carousel.pos
                        readonly property real ad: Math.abs(d)
                        // Scale: 1.0 at the centre (sharp hero at real size) and it falls
                        // smoothly towards the back, symmetric on both sides.
                        readonly property real sc: ad <= 1
                            ? carousel.sideBase + (1 - carousel.sideBase) * Math.pow(1 - ad, 1.35)
                            : carousel.sideBase * Math.pow(0.86, ad - 1)
                        z: Math.round(100 - ad * 10)
                        opacity: Math.max(0, Math.min(1, 1.15 - 0.34 * ad))
                        // Cards past ~3.4 slots are fully transparent anyway.
                        visible: opacity > 0

                        // This card's colours (re-read whenever a new result lands).
                        readonly property var dots: (root.dotRev, root.dotCache[thumbName] || [])

                        // NOT sized: a sized Loader stretches the card to the slot
                        // (that squashed it into a half rectangle). Unsized, it takes
                        // the card's own 720x406.
                        Loader {
                            anchors.centerIn: parent
                            // ready one slot before it can be seen, and built between frames
                            active: slot.ad < 4.5
                            asynchronous: true
                            sourceComponent: Component {
                                Item {
                                    id: card
                                    width: carousel.iw
                                    height: carousel.ih
                                    scale: slot.sc                           // GPU transform only
                                    transformOrigin: Item.Center
                                    // Shear relative to the vertical CENTRE -> it centres itself.
                                    transform: Matrix4x4 { matrix: Qt.matrix4x4(1, carousel.skew, 0, -carousel.skew * carousel.ih / 2,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1) }

                                    // Frame: dark base + subtle edge.
                                    G2Rect {
                                        anchors.fill: parent
                                        radius: carousel.corner
                                        smoothing: carousel.squircle
                                        color: Colors.bg
                                        border.width: Preferences.bw(1)
                                        border.color: Colors.hairline
                                    }
                                    // Straight content (inverse shear) + PreserveAspectCrop.
                                    // FIXED size and sourceSize -> it always covers the
                                    // card and keeps the same framing.
                                    Item {
                                        anchors.fill: parent; anchors.margins: carousel.bw; clip: true
                                        layer.enabled: carousel.corner > 0
                                        layer.effect: MultiEffect {
                                            maskEnabled: true
                                            maskSource: cut
                                            maskThresholdMin: 0.5
                                            maskSpreadAtMin: 1.0
                                        }
                                        Image {
                                            anchors.centerIn: parent
                                            width: carousel.imgW
                                            height: carousel.ih
                                            fillMode: Image.PreserveAspectCrop
                                            source: slot.src
                                            asynchronous: true; cache: true; mipmap: true
                                            sourceSize: Qt.size(carousel.imgW, carousel.ih)
                                            // Fade in as it decodes instead of popping.
                                            opacity: status === Image.Ready ? 1 : 0
                                            Behavior on opacity { NumberAnimation { duration: Motion.panel(220); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
                                            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -carousel.skew, 0, carousel.skew * carousel.ih / 2,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1) }
                                        }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: slot.ad < 0.5 ? carousel.applyCurrent() : carousel.go(slot.idx)
                                    }
                                }
                            }
                        }

                    }
                }
            }

            // ── Mouse navigation: previous / next buttons ───────────────────
            // Round buttons at both edges (click = one wallpaper, hold = keep going).
            // Hover and press feedback, dimmed at the ends. Mouse wheel, dragging
            // and clicking a side card keep working as before.
            Repeater {
                model: [-1, 1]
                Rectangle {
                    id: navBtn
                    required property int modelData
                    readonly property bool canGo: modelData < 0 ? carousel.currentIndex > 0
                                                                : carousel.currentIndex < carousel.count - 1
                    width: 44; height: 44; radius: Theme.r(22)
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: 12
                    x: modelData < 0 ? 24 : parent.width - width - 24
                    color: Qt.rgba(Colors.fill3.r, Colors.fill3.g, Colors.fill3.b, navArea.containsMouse && canGo ? 0.9 : 0.7)
                    border.width: Preferences.bw(1)
                    border.color: Qt.rgba(Colors.hairline.r, Colors.hairline.g, Colors.hairline.b, navArea.containsMouse && canGo ? 0.7 : 0.35)
                    opacity: carousel.count > 1 ? (canGo ? 1 : 0.3) : 0
                    scale: navArea.pressed && canGo ? 0.9 : (navArea.containsMouse && canGo ? 1.06 : 1)
                    Behavior on color { ColorAnimation { duration: Motion.panel(160) } }
                    Behavior on border.color { ColorAnimation { duration: Motion.panel(160) } }
                    Behavior on opacity { NumberAnimation { duration: Motion.panel(200) } }
                    Behavior on scale { NumberAnimation { duration: Motion.panel(220); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }

                    StyledText {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -2
                        text: navBtn.modelData < 0 ? "‹" : "›"
                        color: Colors.label
                        font.pixelSize: 30
                    }
                    MouseArea {
                        id: navArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: navBtn.canGo ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onPressed: if (navBtn.canGo) carousel.step(navBtn.modelData)
                    }
                    Timer {                                  // hold to keep moving
                        interval: 260
                        repeat: true
                        running: navArea.pressed && navBtn.canGo
                        onTriggered: carousel.step(navBtn.modelData)
                    }
                }
            }

            // ── Colour line ─────────────────────────────────────────────────
            // A thin gradient line under the centred wallpaper through its dark /
            // accent / light colours, hex codes underneath. Click a colour (left,
            // middle or right third) or press 1-3 to use it as the theme colour,
            // 0 = automatic. Interaction rules from both systems:
            //  • Material 3: hover/press state, 40 px touch zones, emphasized
            //    decelerate easing for appear/fade.
            //  • Apple HIG: instant feedback (line thickens, label lifts), a marker
            //    that springs onto the chosen colour, a caption that says what a
            //    click does and what is in use.
            Item {
                id: colorLine
                readonly property int nearIdx: carousel.count > 0 ? Math.max(0, Math.min(carousel.count - 1, Math.round(carousel.pos))) : 0
                readonly property string curName: carousel.count > 0 ? String(displayModel.get(nearIdx).fileName || "") : ""
                readonly property var cols: (root.dotRev, root.dotCache[curName] || [])
                readonly property bool ready: cols.length === 3
                property int hoverIdx: -1
                readonly property int shownIdx: hoverIdx >= 0 ? hoverIdx : root.pickedDot
                readonly property var names: ["Dark", "Accent", "Light"]
                // Own colour properties so the gradient can crossfade between wallpapers.
                property color c0: ready ? cols[0] : "transparent"
                property color c1: ready ? cols[1] : "transparent"
                property color c2: ready ? cols[2] : "transparent"
                Behavior on c0 { ColorAnimation { duration: Motion.panel(340); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.inOut } }
                Behavior on c1 { ColorAnimation { duration: Motion.panel(340); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.inOut } }
                Behavior on c2 { ColorAnimation { duration: Motion.panel(340); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.inOut } }

                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height / 2 + 12 + carousel.ih / 2 + 30
                width: carousel.iw * 0.85
                height: 70
                opacity: ready ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Motion.panel(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
                transform: Translate {                               // rises 8 px into place
                    y: colorLine.ready ? 0 : 8
                    Behavior on y { NumberAnimation { duration: Motion.panel(420); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
                }

                // The line: grows a little while hovered so it reads as a control.
                Rectangle {
                    id: bar
                    y: 14 - height / 2
                    width: parent.width
                    height: colorLine.hoverIdx >= 0 ? 5 : 3
                    radius: Theme.circle(height)
                    Behavior on height { NumberAnimation { duration: Motion.panel(160); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: colorLine.c0 }
                        GradientStop { position: 0.5; color: colorLine.c1 }
                        GradientStop { position: 1.0; color: colorLine.c2 }
                    }
                }

                // Markers: a springy ring on the chosen colour, a faint ghost on hover.
                Repeater {
                    model: 3
                    Rectangle {
                        required property int index
                        readonly property bool picked: root.pickedDot === index
                        readonly property bool hovered: colorLine.hoverIdx === index
                        width: 14; height: 14; radius: Theme.r(7)
                        x: index * (colorLine.width / 2) - width / 2
                        y: 14 - height / 2
                        color: colorLine.ready ? colorLine.cols[index] : "transparent"
                        border.width: Preferences.bw(2)
                        border.color: Colors.label
                        opacity: picked ? 1 : (hovered ? 0.7 : 0)
                        scale: picked ? 1 : (hovered ? 0.8 : 0.4)
                        Behavior on opacity { NumberAnimation { duration: Motion.panel(160) } }
                        Behavior on scale { NumberAnimation { duration: Motion.panel(360); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
                    }
                }

                // Hex codes (left / middle / right), brighter on hover or when in use.
                Repeater {
                    model: 3
                    StyledText {
                        id: hexLabel
                        required property int index
                        readonly property bool active: colorLine.hoverIdx === index || root.pickedDot === index
                        text: colorLine.ready ? String(colorLine.cols[index]).slice(0, 7).toUpperCase() : ""
                        color: Colors.label
                        font.pixelSize: 11
                        y: 30 + (colorLine.hoverIdx === index ? -1 : 0)
                        x: index === 0 ? 0 : (index === 1 ? (colorLine.width - width) / 2 : colorLine.width - width)
                        opacity: active ? 1 : (colorLine.shownIdx >= 0 ? 0.4 : 0.62)
                        Behavior on opacity { NumberAnimation { duration: Motion.panel(160) } }
                        Behavior on y { NumberAnimation { duration: Motion.panel(160); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
                    }
                }

                // Three touch zones (one third each), covering the line and the labels.
                Repeater {
                    model: 3
                    MouseArea {
                        required property int index
                        x: index * colorLine.width / 3
                        y: 0
                        width: colorLine.width / 3
                        height: 44
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: {
                            if (containsMouse) colorLine.hoverIdx = index
                            else if (colorLine.hoverIdx === index) colorLine.hoverIdx = -1
                        }
                        onClicked: root.togglePick(index)
                    }
                }

                // Caption: what it is, what a click does, what is in use.
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 52
                    color: Colors.label
                    font.pixelSize: 11
                    opacity: colorLine.shownIdx >= 0 ? 0.95 : 0.5
                    Behavior on opacity { NumberAnimation { duration: Motion.panel(160) } }
                    text: {
                        const i = colorLine.shownIdx
                        if (i < 0) return "Pick a theme colour  -  1 2 3"
                        const act = colorLine.hoverIdx >= 0
                            ? (root.pickedDot === i ? "click to unpick" : "click to use")
                            : "in use"
                        return colorLine.names[i] + " (" + ["dark", "smart", "light"][i] + " mode)  -  " + act
                    }
                }
            }

            // Empty state.
            StyledText {
                anchors.centerIn: parent
                visible: displayModel.count === 0
                text: wallModel.count === 0
                    ? I18n.tr("No wallpapers in {0}", "~/Pictures/wallpapers")
                    : (Theme.mode !== "wallpaper" && Theme.preset
                        ? "No wallpapers match the " + Theme.preset + " theme"
                        : I18n.tr("No wallpapers in {0}", "~/Pictures/wallpapers"))
                color: Colors.label
                font.pixelSize: Appearance.fsL
                opacity: 0.85
                layer.enabled: true
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: "#000000"
                    shadowOpacity: Surface.shadowOpacity * 0.55
                    shadowBlur: BarSettings.shadowSize
                    shadowVerticalOffset: 1
                }
            }
        }
    }
}
