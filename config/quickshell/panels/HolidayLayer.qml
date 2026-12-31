// HolidayLayer.qml - the holiday decorations: falling things you can touch, and a mascot.
//
//   qs ipc call holiday toggle | celebrate | play | preview <id> | reset
//
// Input: the snow window passes clicks through everywhere except the small particle hit
// regions. In play mode it takes the whole screen (Esc or right click leaves).
// Nothing exists while holidays are off, so there is no cost when you are working.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../core"
import "../components"
import "../core/SnowPile.js" as Pile

Scope {
    id: root

    readonly property var active: HolidayState.active
    readonly property string mode: Preferences.holidaySnow       // off | sometimes | always
    readonly property bool previewing: HolidayState.preview !== ""
    property bool shower: false
    readonly property bool snowing: HolidayState.visible && !Preferences.reducedMotion
        && (HolidayState.playing || previewing || mode === "always" || (mode === "sometimes" && shower))

    function startShower() {
        if (!HolidayState.visible) return
        shower = true
        showerEnd.restart()
    }
    Connections { target: HolidayState; function onCelebrate() { root.startShower() } }
    Timer { id: showerEnd; interval: 12000; onTriggered: root.shower = false }
    Timer { interval: 1800000; running: HolidayState.visible && root.mode === "sometimes"; repeat: true; onTriggered: root.startShower() }

    IpcHandler {
        target: "holiday"
        function celebrate(): void { HolidayState.celebrate() }
        function toggle(): void { HolidayState.setEnabled(!Preferences.holidaysEnabled) }
        function play(): void { if (HolidayState.playing) HolidayState.playing = false; else HolidayState.play() }
        function preview(id: string): void { HolidayState.tryOut(id) }
        function reset(): void { HolidayState.stopPreview() }
        function menu(): void { if (HolidayState.visible) HolidayState.cardOpen = !HolidayState.cardOpen }
    }

    // ---- snow: one window per screen ------------------------------------------------
    Variants {
        model: Quickshell.screens
        Scope {
            id: perScreen
            required property var modelData
            property bool alive: false        // stays true briefly so snow can fade out
            readonly property bool wanted: root.snowing
            onWantedChanged: if (wanted) { gone.stop(); alive = true } else gone.restart()
            Component.onCompleted: alive = wanted
            Timer { id: gone; interval: Motion.ms(700) + 50; onTriggered: perScreen.alive = false }

            // the drift at the bottom of this screen
            // Only Christmas grows a drift. Confetti holidays stay lightweight, floating particles.
            readonly property bool piling: HolidayState.visible && HolidayState.canBuild
                && Preferences.holidayPile && !Preferences.reducedMotion
            readonly property int floorGap: BarSettings.enabled && BarSettings.activePosition === "bottom" ? 46 : 0
            property var drift: Pile.create(modelData.width)
            property int driftRev: 0           // bumped to repaint
            property bool hasDrift: false
            function changed() { hasDrift = !Pile.empty(drift); driftRev++ }

            // the pointer, so the snowman can watch it
            property real cursorX: -10000
            property real cursorY: -10000
            Process {
                running: perScreen.piling && perScreen.ballCount >= 2
                command: ["python3", Quickshell.shellDir + "/scripts/cursorwatch.py"]
                stdout: SplitParser {
                    onRead: line => {
                        const p = line.split(" ").filter(v => v !== "")
                        if (p.length !== 2) return
                        // Hyprland reports unscaled pixels (Settings > Appearance > UI scale)
                        const f = Number(Quickshell.env("QT_SCALE_FACTOR")) || 1, scr = perScreen.modelData
                        perScreen.cursorX = scr.x + (Number(p[0]) - scr.x) / f
                        perScreen.cursorY = scr.y + (Number(p[1]) - scr.y) / f
                    }
                }
            }

            // snowmen
            property var balls: []
            property int ballCount: 0
            property var bursts: []
            property int burstCount: 0
            property int burstRev: 0
            property int held: -1
            property bool moving: false
            property int snowfallElapsedMs: 0
            property real pointerX: -1000
            property real pointerUp: -1000
            property bool pointerActive: false
            function roomFor() {                  // start of a building session: make sure there is snow
                Pile.fill(drift, 22)
                changed()
            }
            readonly property bool building: HolidayState.playing && HolidayState.canBuild && piling
            onBuildingChanged: if (building) roomFor(); else drop()
            function grab(x, up) {                // true if the press was for a ball
                let i = Pile.pick(balls, x, up)
                if (i < 0) {
                    if (up > Pile.at(drift, x) + 24 || balls.length >= Pile.BALLS) return false
                    balls.push(Pile.ball(x, up))
                    i = balls.length - 1
                }
                const b = balls.splice(i, 1)[0]   // the held ball is drawn on top
                b.held = true
                balls.push(b)
                held = balls.length - 1
                ballCount = balls.length
                clock = Date.now() % 100000000 / 1000
                drag(x, up)
                refigure()
                return true
            }
            function drag(x, up) {
                if (held < 0) return
                Pile.aim(balls[held], x, up, Date.now())
                moving = true
            }
            function drop() {
                if (held < 0) return
                Pile.release(balls, held, Date.now())
                held = -1
                moving = true
            }
            property var figs: []              // what the snowman layer draws
            property real clock: 0             // seconds, drives their animation
            function refigure() { figs = Pile.figures(balls, drift, clock) }
            FrameAnimation {
                running: perScreen.piling && perScreen.moving
                onTriggered: {
                    const dt = Math.min(frameTime, 0.04)
                    if (perScreen.held >= 0) {
                        Pile.follow(perScreen.balls, perScreen.held, perScreen.drift, dt)
                        perScreen.changed()            // rolling eats into the drift
                    }
                    const ballsMoving = Pile.fall(
                        perScreen.balls, perScreen.drift, dt, perScreen.clock, perScreen.bursts,
                        perScreen.modelData.width, perScreen.pointerX, perScreen.pointerUp, perScreen.pointerActive
                    )
                    const hadBursts = perScreen.bursts.length > 0
                    const burstsMoving = Pile.stepBursts(
                        perScreen.bursts, dt, perScreen.drift, perScreen.modelData.width
                    )
                    // The falling clumps are real snow mass: repaint the height-field
                    // as each fragment settles into the growing impact mound.
                    if (hadBursts) perScreen.changed()
                    perScreen.ballCount = perScreen.balls.length
                    perScreen.burstCount = perScreen.bursts.length
                    perScreen.burstRev++
                    perScreen.moving = ballsMoving || burstsMoving || perScreen.held >= 0
                }
            }
            Timer {                            // full rate while you play, gentle when idle
                interval: perScreen.building || perScreen.moving ? 16 : 33
                repeat: true
                running: perScreen.piling && (perScreen.ballCount > 0 || perScreen.burstCount > 0)
                onTriggered: { perScreen.clock = Date.now() % 100000000 / 1000; perScreen.refigure() }
            }
            Connections {
                target: HolidayState
                function onSweep() { Pile.melt(perScreen.drift, Pile.MAX); perScreen.balls = []; perScreen.bursts = []; perScreen.held = -1; perScreen.ballCount = 0; perScreen.burstCount = 0; perScreen.burstRev++; perScreen.figs = []; perScreen.changed() }
            }
            Timer {
                interval: 200
                repeat: true
                running: perScreen.piling && (root.snowing || perScreen.hasDrift)
                onTriggered: {
                    if (root.snowing) {
                        perScreen.snowfallElapsedMs += 200
                        if (perScreen.snowfallElapsedMs >= Pile.LAYER_INTERVAL_MS) {
                            const layers = Math.floor(perScreen.snowfallElapsedMs / Pile.LAYER_INTERVAL_MS)
                            perScreen.snowfallElapsedMs -= layers * Pile.LAYER_INTERVAL_MS
                            Pile.layer(perScreen.drift, Pile.LAYER_HEIGHT * layers)
                        }
                        Pile.drift(perScreen.drift, 0.2, Pile.FINE_SNOW_RATE)
                    } else {
                        Pile.melt(perScreen.drift, 0.012)       // a full drift fades over roughly twelve minutes
                    }
                    Pile.settle(perScreen.drift)
                    Pile.settleResting(perScreen.balls, perScreen.drift)
                    perScreen.changed()
                }
            }
            LazyLoader {
                active: perScreen.piling && (perScreen.hasDrift || perScreen.ballCount > 0 || perScreen.burstCount > 0)
                PanelWindow {
                    screen: perScreen.modelData
                    anchors { left: true; right: true; bottom: true }
                    margins.bottom: perScreen.floorGap
                    implicitHeight: (perScreen.building || perScreen.moving || perScreen.burstCount > 0)
                        ? perScreen.modelData.height - perScreen.floorGap : 300   // keep falling balls and powder inside the full-screen canvas
                    color: "transparent"
                    exclusionMode: ExclusionMode.Ignore
                    WlrLayershell.layer: HolidayState.playing || root.previewing ? WlrLayer.Overlay : WlrLayer.Top
                    WlrLayershell.namespace: "holiday-pile"
                    mask: Region {}            // never takes a click
                    Canvas {
                        anchors.fill: parent
                        opacity: 1
                        readonly property int rev: perScreen.driftRev
                        readonly property var h: root.active[0] ?? null
                        onRevChanged: requestPaint()
                        onHChanged: requestPaint()
                        onPaint: {
                            const c = getContext("2d")
                            c.reset()
                            if (!h) return
                            // This canvas is only loaded for Christmas; confetti holidays never form a pile.
                            Pile.draw(c, perScreen.drift, height, true, [])
                        }
                    }
                    Canvas {                   // soft powder burst when a dropped ball hits hard
                        anchors.fill: parent
                        readonly property int rev: perScreen.burstRev
                        onRevChanged: requestPaint()
                        onPaint: {
                            const c = getContext("2d")
                            c.reset()
                            Pile.drawBursts(c, perScreen.bursts, height)
                        }
                    }
                    Repeater {                 // one small canvas per figure
                        model: Pile.BALLS
                        Canvas {
                            required property int index
                            readonly property var fig: HolidayState.canBuild ? (perScreen.figs[index] ?? null) : null
                            visible: !!fig
                            width: 180
                            height: 280
                            x: fig ? Math.round(fig.balls[0].x) - width / 2 : 0
                            // keeps the bottom ball near the canvas floor, wherever it is on screen
                            readonly property real lift: fig ? Math.max(0, Math.floor(fig.balls[0].y - fig.balls[0].r) - 20) : 0
                            y: parent.height - height - lift
                            onFigChanged: requestPaint()
                            onPaint: {
                                const c = getContext("2d")
                                c.reset()
                                if (!fig) return
                                const scr = perScreen.modelData
                                const top = scr.height - perScreen.floorGap - parent.height
                                const look = perScreen.cursorX > -10000
                                    ? { x: perScreen.cursorX - scr.x - x, y: perScreen.cursorY - scr.y - top - y } : null
                                Pile.drawFigure(c, fig, width / 2 + fig.balls[0].x - Math.round(fig.balls[0].x), height + lift, perScreen.clock, look)
                            }
                        }
                    }
                }
            }

            LazyLoader {
                active: perScreen.alive
                PanelWindow {
                    id: sky
                    screen: perScreen.modelData
                    readonly property bool playing: HolidayState.playing
                    property var catchers: new Array(22).fill(null)
                    property point pointer: Qt.point(-1000, -1000)
                    property bool stirring: false
                    // one shared breeze, so the whole sky leans together and gusts slowly
                    property real windClock: 0
                    property real wind: 0
                    readonly property bool snowSky: root.active.length > 0 && root.active[0].id === "christmas"

                    anchors { top: true; left: true; right: true; bottom: true }
                    color: "transparent"
                    exclusionMode: ExclusionMode.Ignore
                    WlrLayershell.layer: playing || root.previewing ? WlrLayer.Overlay : WlrLayer.Top
                    WlrLayershell.namespace: "holiday-snow"
                    WlrLayershell.keyboardFocus: playing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
                    mask: playing ? everything : flakesOnly

                    Region { id: everything; item: field }
                    Region {
                        id: flakesOnly
                        Region { item: sky.catchers[0] ?? null }
                        Region { item: sky.catchers[1] ?? null }
                        Region { item: sky.catchers[2] ?? null }
                        Region { item: sky.catchers[3] ?? null }
                        Region { item: sky.catchers[4] ?? null }
                        Region { item: sky.catchers[5] ?? null }
                        Region { item: sky.catchers[6] ?? null }
                        Region { item: sky.catchers[7] ?? null }
                        Region { item: sky.catchers[8] ?? null }
                        Region { item: sky.catchers[9] ?? null }
                        Region { item: sky.catchers[10] ?? null }
                        Region { item: sky.catchers[11] ?? null }
                        Region { item: sky.catchers[12] ?? null }
                        Region { item: sky.catchers[13] ?? null }
                        Region { item: sky.catchers[14] ?? null }
                        Region { item: sky.catchers[15] ?? null }
                        Region { item: sky.catchers[16] ?? null }
                        Region { item: sky.catchers[17] ?? null }
                        Region { item: sky.catchers[18] ?? null }
                        Region { item: sky.catchers[19] ?? null }
                        Region { item: sky.catchers[20] ?? null }
                        Region { item: sky.catchers[21] ?? null }
                    }

                    // shove every flake near (x, y) away from it
                    function push(x, y, radius, force, moveX, moveY, disturbBed) {
                        const travel = Math.sqrt((moveX || 0) * (moveX || 0) + (moveY || 0) * (moveY || 0))
                        const moveLength = Math.max(1, travel)
                        for (let i = 0; i < flakes.count; i++) {
                            const f = flakes.itemAt(i)
                            if (!f) continue
                            const dx = f.px - x, dy = f.py - y
                            const d = Math.sqrt(dx * dx + dy * dy)
                            if (d > radius) continue
                            const falloff = Math.pow(1 - d / radius, 1.35)
                            const nx = d > 1 ? dx / d : (moveX ? -moveX / moveLength : (f.index % 2 ? 1 : -1))
                            const ny = d > 1 ? dy / d : (moveY ? -moveY / moveLength : -0.35)
                            const wake = Math.min(220, travel * 5.5)
                            const impulse = force * falloff
                            f.vx += nx * impulse + (moveX || 0) / moveLength * wake * falloff * 0.35
                            f.vy += ny * impulse + (moveY || 0) / moveLength * wake * falloff * 0.35
                            f.spin += (nx - ny * 0.35) * impulse * 1.7
                        }
                        const floor = height - perScreen.floorGap
                        if (perScreen.piling && perScreen.bursts.length > 0) {
                            Pile.pushBursts(perScreen.bursts, x, floor - y, radius, force * 0.42, moveX, moveY)
                        }
                        if (disturbBed !== false && perScreen.piling && !perScreen.building && y > floor - 100) {
                            Pile.sweep(perScreen.drift, x, radius * 0.6)
                            perScreen.changed()
                        }
                    }

                    Item {
                        id: field
                        anchors.fill: parent
                        focus: sky.playing
                        Keys.onEscapePressed: HolidayState.playing = false
                        opacity: root.snowing ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Motion.ms(700) } }

                        Rectangle {           // soft scrim so you know you're in play mode
                            anchors.fill: parent
                            color: "#000000"
                            opacity: sky.playing ? 0.22 : 0
                            Behavior on opacity { NumberAnimation { duration: Motion.ms(250) } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: sky.playing
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            readonly property real floor: sky.height - perScreen.floorGap
                            onReleased: {
                                sky.pointer = Qt.point(mouseX, mouseY)
                                sky.stirring = true
                                perScreen.pointerX = mouseX
                                perScreen.pointerUp = floor - mouseY
                                perScreen.pointerActive = true
                                perScreen.drop()
                            }
                            onCanceled: {
                                perScreen.pointerActive = false
                                perScreen.drop()
                            }
                            onPositionChanged: e => {
                                const hasPreviousPointer = sky.pointer.x >= 0 && sky.pointer.y >= 0
                                const dx = hasPreviousPointer ? e.x - sky.pointer.x : 0
                                const dy = hasPreviousPointer ? e.y - sky.pointer.y : 0
                                sky.pointer = Qt.point(e.x, e.y)
                                sky.stirring = true
                                perScreen.pointerX = e.x
                                perScreen.pointerUp = floor - e.y
                                perScreen.pointerActive = true
                                if (perScreen.held >= 0) { perScreen.drag(e.x, floor - e.y); return }
                                if (Math.abs(dx) + Math.abs(dy) > 1.5)
                                    sky.push(e.x, e.y, 154, 128, dx, dy, false)
                            }
                            onExited: {
                                sky.stirring = false
                                perScreen.pointerActive = false
                            }
                            onPressed: e => {
                                sky.pointer = Qt.point(e.x, e.y)
                                perScreen.pointerX = e.x
                                perScreen.pointerUp = floor - e.y
                                if (e.button === Qt.RightButton) HolidayState.playing = false
                                else if (perScreen.building && perScreen.grab(e.x, floor - e.y)) sky.stirring = false
                                else { sky.push(e.x, e.y, 320, 900); ripple.at(e.x, e.y) }
                            }
                        }

                        Repeater {             // far-off snow: small, slow, never takes the pointer
                            id: farSnow
                            model: sky.snowSky ? 120 : 0
                            Rectangle {
                                required property int index
                                readonly property real depth: 0.35 + (index * 37 % 100) / 100 * 0.65
                                property real px: Math.random() * sky.width
                                property real py: Math.random() * sky.height
                                property real phase: Math.random() * 6.28
                                width: 1.5 + depth * 3; height: width; radius: width / 2
                                x: px; y: py
                                color: Pile.SNOW
                                opacity: 0.75
                                function step(dt) {
                                    phase += dt * (0.6 + depth)
                                    px += (sky.wind * depth + Math.sin(phase) * 8 + Math.sin(phase * 2.7 + index) * 6 * depth) * dt
                                    py += (16 + depth * 34) * dt
                                    if (py > sky.height) { py = -6; px = Math.random() * sky.width }
                                    if (px < -6) px += sky.width + 12
                                    else if (px > sky.width + 6) px -= sky.width + 12
                                }
                            }
                        }

                        Repeater {
                            id: flakes
                            model: 22
                            onItemAdded: (i, item) => {
                                const c = sky.catchers.slice()
                                c[i] = item
                                sky.catchers = c
                            }
                            Item {
                                id: f
                                required property int index
                                readonly property var h: root.active.length ? root.active[index % root.active.length] : null
                                // Invisible soft hit halos make nearby pieces react as the pointer passes.
                                // The layer only takes input inside these small regions; the desktop remains clickable elsewhere.
                                readonly property bool pointerReactive: Preferences.holidayTouch
                                readonly property real size: index < 3 ? 18 + index * 2 : 7 + index % 4 * 2
                                readonly property real hitSize: pointerReactive ? Math.max(size + 8, 56) : 0
                                readonly property bool paper: !h || h.glyphs.length === 0
                                readonly property color tone: h ? h.colors[index % h.colors.length] : "white"
                                property real px: -100
                                property real py: -100
                                property bool seeded: false
                                property real vx: 0
                                property real vy: 40
                                property real spin: 0
                                property real angle: Math.random() * 360
                                property real phase: Math.random() * 6.28
                                property real popped: 0
                                property point cursorPrevious: Qt.point(-1000, -1000)
                                property bool hasCursorPrevious: false

                                // When touch is off the hit region collapses, but the visual particle remains.
                                width: hitSize
                                height: hitSize
                                x: px - width / 2
                                y: py - height / 2

                                function respawn() {
                                    px = Math.random() * sky.width
                                    py = -size
                                    vx = 0; vy = 0; popped = 0; spin = 0
                                }
                                function step(dt) {
                                    if (!seeded) {      // spread out so the sky fills quickly
                                        px = Math.random() * sky.width
                                        py = sky.height * (Math.random() * 1.1 - 0.6)
                                        seeded = true
                                    }
                                    const confetti = h && h.motion === "confetti"
                                    const fall = confetti ? 54 + size * 2.2 : 18 + size * 3.1   // big flakes fall faster
                                    const breeze = confetti ? 0 : sky.wind * (0.5 + 6 / size)          // small ones drift more
                                    phase += dt * (0.75 + index % 4 * 0.2)
                                    const ease = 1 - Math.exp(-dt * (confetti ? 0.95 : 1.45))
                                    vx += (breeze + Math.sin(phase) * (confetti ? 20 : 13) - vx) * ease
                                    vy += (fall - vy) * ease
                                    spin += ((confetti ? (index % 2 ? 187 : -187) : vx * 1.2) - spin) * ease
                                    px += vx * dt
                                    py += vy * dt
                                    angle += spin * dt
                                    if (px < -30) px += sky.width + 60
                                    else if (px > sky.width + 30) px -= sky.width + 60
                                    const floor = sky.height - perScreen.floorGap
                                    if (perScreen.piling && !confetti && vy > 0 && py > floor - Pile.at(perScreen.drift, px)) {
                                        Pile.add(perScreen.drift, px, size * 0.22)
                                        perScreen.changed()
                                        respawn()
                                    } else if (py > sky.height + 40) respawn()
                                }

                                Rectangle {          // a plain flat snowflake dot
                                    visible: sky.snowSky
                                    anchors.centerIn: parent
                                    width: f.size; height: width; radius: width / 2
                                    color: Pile.SNOW
                                    scale: 1 + f.popped
                                    opacity: 0.95 * (1 - f.popped)
                                }
                                Text {
                                    visible: !f.paper && !sky.snowSky
                                    anchors.centerIn: parent
                                    text: f.paper ? "" : String.fromCodePoint(f.h.glyphs[f.index % f.h.glyphs.length])
                                    color: f.tone
                                    style: Text.Outline
                                    styleColor: "#40000000"
                                    font.family: M3.font
                                    font.pixelSize: f.size
                                    rotation: f.angle
                                    scale: 1 + f.popped
                                    opacity: 0.7 * (1 - f.popped)
                                }
                                Rectangle {          // small, softly shaded paper flecks
                                    visible: f.paper && !sky.snowSky
                                    anchors.centerIn: parent
                                    width: f.size * 0.58; height: f.size * 0.86; radius: 2
                                    color: f.tone
                                    border.width: 0.6
                                    border.color: Qt.darker(f.tone, 1.16)
                                    rotation: f.angle
                                    scale: 1 + f.popped
                                    opacity: 0.84 * (1 - f.popped)
                                    transform: Scale { origin.x: f.size * 0.29; xScale: Math.max(0.15, Math.abs(Math.cos(f.phase * 2))) }
                                    Rectangle {
                                        x: 1.5; y: 1.5; width: Math.max(1, parent.width - 3); height: 1.2
                                        radius: 1; color: Qt.alpha("#ffffff", 0.42)
                                    }
                                }

                                HoverHandler {
                                    enabled: f.pointerReactive && !sky.playing
                                    cursorShape: Qt.PointingHandCursor
                                    onHoveredChanged: {
                                        if (hovered) {
                                            f.cursorPrevious = point.scenePosition
                                            f.hasCursorPrevious = true
                                            sky.push(point.scenePosition.x, point.scenePosition.y, 132, 170)
                                        } else f.hasCursorPrevious = false
                                    }
                                    onPointChanged: {
                                        if (!hovered || sky.playing) return
                                        const p = point.scenePosition
                                        if (f.hasCursorPrevious) {
                                            const dx = p.x - f.cursorPrevious.x, dy = p.y - f.cursorPrevious.y
                                            if (dx * dx + dy * dy > 0.8)
                                                sky.push(p.x, p.y, 148, 230, dx, dy)
                                        }
                                        f.cursorPrevious = p
                                        f.hasCursorPrevious = true
                                    }
                                }
                                TapHandler {
                                    enabled: f.pointerReactive && !sky.playing
                                    onTapped: { sky.push(f.px, f.py, 220, 520); ripple.at(f.px, f.py); pop.restart() }
                                }
                                SequentialAnimation {
                                    id: pop
                                    NumberAnimation { target: f; property: "popped"; from: 0; to: 1; duration: Motion.ms(240); easing.type: Easing.OutQuad }
                                    ScriptAction { script: f.respawn() }
                                }
                            }
                        }

                        Rectangle {           // ring where you clicked
                            id: ripple
                            property real t: 1
                            property real cx: 0
                            property real cy: 0
                            function at(x, y) { cx = x; cy = y; spread.restart() }
                            width: 30 + t * 220; height: width; radius: width / 2
                            x: cx - width / 2; y: cy - height / 2
                            color: "transparent"
                            border.width: 1.5
                            border.color: root.active.length ? root.active[0].accent : M3.primary
                            opacity: 1 - t
                            visible: t < 1
                            NumberAnimation { id: spread; target: ripple; property: "t"; from: 0; to: 1; duration: Motion.ms(450); easing.type: Easing.OutCubic }
                        }

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: sky.playing ? 64 : 40
                            width: hint.implicitWidth + 32; height: 36; radius: 18
                            color: Surface.fill(Colors.bg)
                            opacity: sky.playing ? 1 : 0
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: Motion.ms(220) } }
                            Behavior on y { NumberAnimation { duration: Motion.ms(300); easing.type: Easing.OutBack } }
                            Text {
                                id: hint
                                anchors.centerIn: parent
                                text: perScreen.building ? "Drag along the snow to roll a ball \u00b7 stack two or three \u00b7 Esc to finish"
                                                         : "Stir with the mouse \u00b7 click to burst \u00b7 Esc to leave"
                                font.family: M3.font
                                font.pixelSize: 12
                                color: Colors.fg
                            }
                        }
                    }

                    FrameAnimation {
                        running: sky.width > 0 && sky.height > 0 && (root.snowing || sky.playing)
                        onTriggered: {
                            const dt = Math.min(frameTime, 0.05)     // no teleporting after a stall
                            sky.windClock += dt
                            sky.wind = Math.sin(sky.windClock * 0.23) * 18 + Math.sin(sky.windClock * 0.71 + 1) * 9
                            for (let i = 0; i < farSnow.count; i++) {
                                const s = farSnow.itemAt(i)
                                if (s) s.step(dt)
                            }
                            if (sky.playing && sky.stirring) sky.push(sky.pointer.x, sky.pointer.y, 150, 4200 * dt)
                            for (let i = 0; i < flakes.count; i++) {
                                const f = flakes.itemAt(i)
                                if (f) f.step(dt)
                            }
                        }
                    }
                }
            }
        }
    }

    HolidayPanel {}       // the menu opened from the bar

    // ---- ornament and greeting, bottom right -------------------------------------
    LazyLoader {
        active: HolidayState.visible && Preferences.holidayMascot
        PanelWindow {
            id: den
            screen: ShellState.focusedScreen
            anchors { right: true; bottom: true }
            margins {
                right: BarSettings.enabled && BarSettings.activePosition === "right" ? 52 : 10
                bottom: BarSettings.enabled && BarSettings.activePosition === "bottom" ? 52 : 6
            }
            implicitWidth: 330
            implicitHeight: 170
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: root.previewing ? WlrLayer.Overlay : WlrLayer.Top
            WlrLayershell.namespace: "holiday"
            mask: Region {
                Region { item: buddy }
                Region { item: card.visible ? card : null }
            }

            property int which: 0
            property int line: 0
            property int pokes: 0
            property bool talking: true
            readonly property var h: root.active.length ? root.active[which % root.active.length] : null

            function say() {
                talking = true
                hush.restart()
            }
            Timer { id: hush; interval: 3500; running: true; onTriggered: { if (cardHover.hovered) restart(); else den.talking = false } }
            Timer { id: calm; interval: 1600; onTriggered: den.pokes = 0 }
            Connections { target: HolidayState; function onCelebrate() { buddy.poke(); den.say() } }

            Rectangle {
                id: card
                anchors.right: parent.right
                anchors.rightMargin: 72
                y: parent.height - height - 18
                readonly property bool open: cardHover.hovered
                width: open ? 232 : title.implicitWidth + 28
                height: col.implicitHeight + 16
                radius: Math.min(height / 2, M3.cornerL)
                bottomRightRadius: M3.cornerXS
                color: Surface.fill(Colors.bg)
                transformOrigin: Item.BottomRight
                scale: den.talking ? 1 : 0.4
                opacity: den.talking ? 1 : 0
                visible: opacity > 0.01
                Behavior on scale { NumberAnimation { duration: Motion.ms(340); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
                Behavior on opacity { NumberAnimation { duration: Motion.ms(160) } }
                HoverHandler { id: cardHover }

                Column {
                    id: col
                    x: 14; y: 8
                    width: parent.width - 28
                    spacing: 6
                    Text {
                        id: title
                        width: card.open ? parent.width : implicitWidth
                        text: den.h ? den.h.name : ""
                        font.family: M3.font
                        font.pixelSize: M3.labelSize
                        font.weight: Font.Medium
                        color: Colors.fg
                        wrapMode: Text.WordWrap
                    }
                    Text {
                        visible: card.open
                        width: parent.width
                        text: {
                            if (!den.h) return ""
                            const d = HolidayState.now
                            if (den.h.id === "newyear" && d.getMonth() === 11) {
                                const left = Math.ceil((new Date(d.getFullYear() + 1, 0, 1) - d) / 60000)
                                return "Countdown: " + Math.floor(left / 60) + " h " + (left % 60) + " min to go!"
                            }
                            return den.h.lines[den.line % den.h.lines.length]
                        }
                        font.family: M3.font
                        font.pixelSize: M3.labelSize
                        color: Colors.label2
                        wrapMode: Text.WordWrap
                    }
                    Row {
                        visible: card.open
                        spacing: 6
                        SettingsChip {
                            label: HolidayState.canBuild ? "Build" : "Play"
                            visible: !Preferences.reducedMotion
                            onClicked: { den.talking = false; HolidayState.play() }
                        }
                        SettingsChip { label: "Not today"; onClicked: HolidayState.snooze() }
                    }
                }
            }

            HolidayMascot {
                id: buddy
                property bool dragging: grab.drag.active
                x: den.width - width - 6
                y: den.height - height - 4
                preset: den.h
                happy: grab.containsMouse
                dizzy: den.pokes >= 6
                alive: !Preferences.reducedMotion
                rotation: dragging ? (x - (den.width - width - 6)) * 0.12 : 0

                SpringAnimation { id: homeX; target: buddy; property: "x"; to: den.width - buddy.width - 6; spring: Motion.k(3); damping: Motion.d(0.18) }
                SpringAnimation { id: homeY; target: buddy; property: "y"; to: den.height - buddy.height - 4; spring: Motion.k(3); damping: Motion.d(0.18) }

                MouseArea {
                    id: grab
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                    drag.target: buddy
                    drag.minimumX: 0
                    drag.maximumX: den.width - buddy.width
                    drag.minimumY: 0
                    drag.maximumY: den.height - buddy.height
                    property bool moved: false
                    onPressed: { homeX.stop(); homeY.stop(); moved = false }
                    drag.onActiveChanged: if (drag.active) moved = true
                    onReleased: { homeX.restart(); homeY.restart() }
                    onClicked: {
                        if (moved) return
                        buddy.poke()
                        den.pokes++
                        calm.restart()
                        den.line++
                        if (root.active.length > 1) den.which++
                        den.say()
                        root.startShower()
                    }
                }
            }
        }
    }
}
