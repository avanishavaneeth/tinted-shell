// HolidayMascot.qml - the holiday ornament: a snowflake, a bell, a lantern... drawn in code.
// Drawing and motion only: the owner handles the pointer and calls poke().
import QtQuick
import "../core"

Item {
    id: m
    property var preset: null
    property bool happy: false            // hovered
    property bool dizzy: false
    property bool alive: true             // false: no idle animation
    property real size: 56
    readonly property string kind: {
        if (!preset) return ""
        return preset.id === "christmas" ? Preferences.holidayCharm : preset.charm
    }

    implicitWidth: size
    implicitHeight: size

    function poke() {
        if (kind === "snowflake") turn.restart()
        else ring.restart()
        if (alive) pop.restart()
    }

    Canvas {
        id: art
        anchors.fill: parent
        property string kind: m.kind
        property color tone: m.preset ? m.preset.accent : M3.primary
        property int candles: HolidayState.candles
        property real swing: 0
        property real sway: 0
        property real spin: 0
        property real popScale: 1
        transformOrigin: m.kind === "snowflake" ? Item.Center : Item.Top
        rotation: swing + sway + spin
        scale: (m.happy ? 1.07 : 1) * popScale
        Behavior on scale { NumberAnimation { duration: Motion.ms(240); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
        onKindChanged: requestPaint()
        onToneChanged: requestPaint()
        onCandlesChanged: requestPaint()
        onWidthChanged: requestPaint()
        onPaint: {
            const c = getContext("2d")
            c.reset()
            c.scale(width / 64, height / 64)          // everything below is a 64 x 64 drawing
            c.lineCap = "round"
            c.lineJoin = "round"
            function dot(x, y, r, col) { c.fillStyle = col; c.beginPath(); c.arc(x, y, r, 0, Math.PI * 2); c.fill() }
            function box(x, y, w, h, col) { c.fillStyle = col; c.fillRect(x, y, w, h) }
            function poly(col, pts) {
                c.fillStyle = col; c.beginPath(); c.moveTo(pts[0], pts[1])
                for (let i = 2; i < pts.length; i += 2) c.lineTo(pts[i], pts[i + 1])
                c.closePath(); c.fill()
            }
            function line(col, w, pts) {
                c.strokeStyle = col; c.lineWidth = w; c.beginPath(); c.moveTo(pts[0], pts[1])
                for (let i = 2; i < pts.length; i += 2) c.lineTo(pts[i], pts[i + 1])
                c.stroke()
            }
            function petals(n, dist, r, col) {
                for (let i = 0; i < n; i++) {
                    const a = i / n * Math.PI * 2
                    dot(32 + Math.cos(a) * dist, 32 + Math.sin(a) * dist, r, col)
                }
            }
            switch (kind) {
            case "snowflake":
                // dark pass first, so it reads on light wallpapers too
                for (const pass of [["#3d6f99", 6], ["#eaf6ff", 3]]) {
                    for (let i = 0; i < 6; i++) {
                        c.save(); c.translate(32, 32); c.rotate(i * Math.PI / 3)
                        line(pass[0], pass[1], [0, 0, 0, -28])
                        line(pass[0], pass[1], [-7, -25, 0, -18, 7, -25])
                        line(pass[0], pass[1], [-5, -16, 0, -11, 5, -16])
                        c.restore()
                    }
                }
                dot(32, 32, 4, "#eaf6ff")
                break
            case "bell":
                c.fillStyle = "#f4c04e"; c.beginPath(); c.moveTo(12, 46)
                c.bezierCurveTo(22, 40, 14, 12, 32, 12); c.bezierCurveTo(50, 12, 42, 40, 52, 46); c.closePath(); c.fill()
                box(10, 45, 44, 6, "#dba233"); dot(32, 55, 5, "#dba233")
                line("#ffe4a3", 3, [24, 22, 22, 36])
                poly("#e5484d", [32, 11, 18, 4, 18, 18]); poly("#e5484d", [32, 11, 46, 4, 46, 18]); dot(32, 11, 4, "#c9353b")
                break
            case "firework":
                for (let i = 0; i < 12; i++) {
                    const a = i / 12 * Math.PI * 2, far = i % 2 ? 21 : 28
                    const col = ["#ffd166", "#ff6b8b", "#6ea8ff"][i % 3]
                    line(col, 3, [32 + Math.cos(a) * 9, 32 + Math.sin(a) * 9, 32 + Math.cos(a) * far, 32 + Math.sin(a) * far])
                }
                dot(32, 32, 4, "#ffffff")
                break
            case "flag":
                box(12, 8, 4, 50, "#8a6a4a"); dot(14, 8, 3, "#dba233")
                box(16, 11, 38, 10, "#ff9933"); box(16, 21, 38, 10, "#ffffff"); box(16, 31, 38, 10, "#138808")
                c.strokeStyle = "#1b3a8a"; c.lineWidth = 1.5; c.beginPath(); c.arc(35, 26, 4, 0, Math.PI * 2); c.stroke()
                break
            case "heart":
                dot(21, 23, 13, "#ff4d6d"); dot(43, 23, 13, "#ff4d6d"); poly("#ff4d6d", [9.5, 29, 54.5, 29, 32, 55])
                dot(18, 19, 4, "#ffb3c1")
                break
            case "pumpkin":
                box(29, 8, 6, 11, "#5a7d3a")
                c.fillStyle = "#e8762c"; c.beginPath(); c.ellipse(6, 17, 34, 40); c.fill()
                c.beginPath(); c.ellipse(24, 17, 34, 40); c.fill()
                c.fillStyle = "#ff8c42"; c.beginPath(); c.ellipse(18, 16, 28, 42); c.fill()
                break
            case "lantern":
                line("#ffd166", 2, [32, 2, 32, 12]); box(22, 11, 20, 5, "#ffd166")
                c.fillStyle = "#ff5a4f"; c.beginPath(); c.ellipse(11, 15, 42, 34); c.fill()
                line("#c93c33", 2, [32, 16, 32, 48]); box(22, 48, 20, 5, "#ffd166")
                line("#ffd166", 2, [28, 53, 28, 62]); line("#ffd166", 2, [32, 53, 32, 62]); line("#ffd166", 2, [36, 53, 36, 62])
                break
            case "crescent":
                dot(30, 33, 24, "#ffe29a")
                c.globalCompositeOperation = "destination-out"; dot(40, 27, 21, "#000000")
                c.globalCompositeOperation = "source-over"
                poly("#ffe29a", [48, 28, 50.5, 35, 57, 35, 52, 39.5, 54, 46, 48, 42, 42, 46, 44, 39.5, 39, 35, 45.5, 35])
                break
            case "splash":
                dot(24, 26, 14, "#ff5ec4"); dot(42, 28, 13, "#ffd23f"); dot(32, 43, 14, "#4dd8ff")
                dot(52, 14, 4, "#7bd88f"); dot(10, 47, 5, "#a98bff"); dot(53, 48, 3, "#ff5ec4")
                break
            case "egg":
                c.fillStyle = "#cdb8ff"; c.beginPath(); c.ellipse(13, 6, 38, 52); c.fill()
                line("#ffffff", 3, [16, 30, 22, 25, 28, 30, 34, 25, 40, 30, 48, 25])
                line("#ffd6e8", 4, [17, 43, 47, 43])
                break
            case "konna":
                petals(5, 14, 12, "#ffd23f"); dot(32, 32, 8, "#f5a700"); petals(5, 5, 2, "#8a5a00")
                break
            case "pookalam":
                petals(10, 22, 8, "#ffb000"); petals(8, 13, 8, "#c2185b"); petals(6, 6, 6, "#ffffff"); dot(32, 32, 5, "#ff6b35")
                break
            case "diya":
                c.fillStyle = "#ffab40"; c.beginPath(); c.moveTo(32, 6); c.quadraticCurveTo(48, 28, 32, 36); c.quadraticCurveTo(16, 28, 32, 6); c.fill()
                dot(32, 29, 4, "#fff3c4")
                c.fillStyle = "#b5562f"; c.beginPath(); c.moveTo(6, 38); c.quadraticCurveTo(32, 70, 58, 38); c.closePath(); c.fill()
                line("#e58a5c", 3, [7, 38, 57, 38])
                break
            case "menorah":
                for (let i = 0; i < 9; i++) {
                    const x = 8 + i * 6, helper = i === 4, n = i < 4 ? i : i - 1
                    box(x - 1.5, helper ? 18 : 26, 3, helper ? 30 : 22, tone)
                    if (helper || n >= 8 - candles) dot(x, helper ? 13 : 21, 3, "#ffd166")
                }
                box(7, 46, 50, 4, tone); box(28, 48, 8, 10, tone); box(19, 56, 26, 4, tone)
                break
            }
        }
    }

    SequentialAnimation {                 // idle: hang and sway
        running: m.alive && m.visible && !m.dizzy
        loops: Animation.Infinite
        NumberAnimation { target: art; property: "sway"; to: 4; duration: Motion.loop(1800); easing.type: Easing.InOutSine }
        NumberAnimation { target: art; property: "sway"; to: -4; duration: Motion.loop(1800); easing.type: Easing.InOutSine }
    }
    SequentialAnimation {                 // ring: a damped swing
        id: ring
        NumberAnimation { target: art; property: "swing"; to: 24; duration: Motion.ms(110); easing.type: Easing.OutQuad }
        NumberAnimation { target: art; property: "swing"; to: -18; duration: Motion.ms(190); easing.type: Easing.InOutSine }
        NumberAnimation { target: art; property: "swing"; to: 11; duration: Motion.ms(180); easing.type: Easing.InOutSine }
        NumberAnimation { target: art; property: "swing"; to: -5; duration: Motion.ms(170); easing.type: Easing.InOutSine }
        NumberAnimation { target: art; property: "swing"; to: 0; duration: Motion.ms(160); easing.type: Easing.InOutSine }
    }
    SequentialAnimation {
        id: pop
        NumberAnimation { target: art; property: "popScale"; to: 1.13; duration: Motion.ms(130); easing.type: Easing.OutCubic }
        NumberAnimation { target: art; property: "popScale"; to: 1; duration: Motion.ms(320); easing.type: Easing.OutBack }
    }
    NumberAnimation { id: turn; target: art; property: "spin"; from: 0; to: 360; duration: Motion.ms(760); easing.type: Easing.OutCubic }
    NumberAnimation { running: m.dizzy && m.alive; target: art; property: "spin"; from: 0; to: 360; loops: Animation.Infinite; duration: Motion.loop(760); onStopped: art.spin = 0 }
}
