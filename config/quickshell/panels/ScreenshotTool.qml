import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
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

    component Btn: Rectangle {
        id: btn
        property string icon: ""
        property string label: ""
        property bool sel: false
        property bool primary: false
        property bool outlined: false
        property bool dim: false
        signal hit()
        readonly property color fg: primary ? M3.primaryText : sel ? M3.primaryContainerText : M3.surfaceText
        width: label !== "" ? lbl.implicitWidth + 40 : 32
        height: 32
        radius: Theme.r(label !== "" ? 16 : 10)
        color: primary ? M3.primary : sel ? M3.primaryContainer : "transparent"
        border.width: outlined ? 1 : 0; border.color: M3.outlineVariant
        opacity: dim ? 0.4 : 1
        StateLayer { radius: btn.radius; tint: btn.fg; hovered: area.containsMouse; pressed: area.pressed }
        LineIcon { visible: btn.icon !== ""; anchors.centerIn: parent; name: "shot/" + btn.icon; size: 18; color: btn.fg }
        Text { id: lbl; anchors.centerIn: parent; text: btn.label; color: btn.fg
               font.family: M3.font; font.pixelSize: 12; font.weight: Font.Bold }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.hit() }
    }
    component Divider: Rectangle { width: 1; height: 22; color: M3.outlineVariant; anchors.verticalCenter: parent.verticalCenter }

    property bool active: false
    property string mode: "region"       // region | screen
    property bool capturing: false       // hide the overlay chrome, keep the picture and annotations
    property string pendingGeom: ""
    property string pendingKind: ""
    property int shotId: 0
    // frozen screens and the finished picture live in the private runtime folder
    readonly property string dir: Quickshell.env("XDG_RUNTIME_DIR") || (Quickshell.env("HOME") + "/.cache")

    // copy: clipboard only.  save: ~/Pictures/Screenshots and clipboard.  ocr: text.  math: LaTeX.
    readonly property string afterScript: 'f="$2"; case "$1" in '
        + 'copy) wl-copy --type image/png < "$f" >/dev/null 2>&1; notify-send -i "$f" "Screenshot copied" 2>/dev/null;; '
        + 'save) d="$HOME/Pictures/Screenshots"; mkdir -p "$d"; o="$d/Screenshot_$(date +%Y-%m-%d_%H-%M-%S).png"; cp "$f" "$o" || exit 1; wl-copy --type image/png < "$o" >/dev/null 2>&1; notify-send -i "$o" "Screenshot saved" "$(basename "$o")" 2>/dev/null;; '
        + 'ocr) command -v tesseract >/dev/null || { notify-send "Text copy failed" "tesseract is not installed"; exit 1; }; '
        + 'l=$(tesseract --list-langs 2>/dev/null | tail -n +2 | grep -vxE "osd|equ" | sort | paste -sd+ -); t=$(tesseract "$f" stdout -l "${l:-eng}" 2>/dev/null); '
        + '[ -n "$t" ] || { notify-send "No text found" "Try a tighter or sharper area"; exit 0; }; printf "%s" "$t" | wl-copy; notify-send -- "Text copied" "$t";; '
        + 'math) py="$HOME/.local/share/tint-mathocr/bin/python"; [ -x "$py" ] || { notify-send "Math copy not set up" "Create the venv first"; exit 1; }; '
        + 'notify-send "Reading formula" "This can take a few seconds"; t=$("$py" "$3" "$f" 2>/dev/null); [ -n "$t" ] || { notify-send "Math copy failed" "No formula read"; exit 1; }; '
        + 'printf "%s" "$t" | wl-copy; notify-send -- "LaTeX copied" "$t";; esac; rm -f "$f"'

    // 1. freeze every screen, then show the overlay (so pixelate and the colour picker have pixels)
    Process {
        id: freeze
        command: ["sh", "-c", 'd="$1"; shift; for o in "$@"; do grim -t ppm -o "$o" "$d/qs-freeze-$o.ppm"; done', "_", root.dir]
                 .concat(Quickshell.screens.map(x => x.name))
        onExited: { root.shotId++; root.active = true }
    }
    // 2. grab the finished picture while the overlay shows only image and annotations
    Timer { id: grabDelay; interval: 150; onTriggered: grab.running = true }
    Process {
        id: grab
        command: ["sh", "-c", 'if [ "$1" = ocr ] || [ "$1" = math ]; then s=2; else s=""; fi; grim ${s:+-s $s} -g "$2" "$3"',
                  "_", root.pendingKind, root.pendingGeom, root.dir + "/qs-shot-" + root.pendingKind + ".png"]
        onExited: (code) => {
            root.active = false
            root.capturing = false
            if (code === 0)
                Quickshell.execDetached(["sh", "-c", root.afterScript, "_", root.pendingKind,
                                         root.dir + "/qs-shot-" + root.pendingKind + ".png", Quickshell.shellDir + "/scripts/mathocr.py"])
            else Quickshell.execDetached(["notify-send", "Screenshot failed", "grim could not capture the screen"])
        }
    }

    function start(m) {
        if (active || freeze.running || capturing) return
        mode = m
        freeze.running = true
    }
    function cancel() { active = false }
    onActiveChanged: if (!active) cleanup.restart()
    Timer { id: cleanup; interval: 600; onTriggered: if (!root.active) Quickshell.execDetached(
        ["sh", "-c", 'rm -f "$1"/qs-freeze-*.ppm', "_", root.dir]) }

    IpcHandler {
        target: "screenshot"
        function region() { root.start("region") }
        function fullscreen() { root.start("screen") }
        function cancel() { root.cancel() }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            visible: root.active || shade.opacity > 0.01
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            property bool hasSel: false
            property bool dragging: false
            property real selX: 0
            property real selY: 0
            property real selW: 0
            property real selH: 0

            // ---- annotation state (window coordinates) ----
            property string tool: "cursor"
            property var shapes: []
            property var past: []
            property var future: []
            property var live: null
            property var typing: null            // { x, y } while a text note is being typed
            property bool hideMarks: false
            property color ink: "#f2675c"
            property int weight: 3
            readonly property var inks: ["#f2675c", "#f0a040", "#e8c440", "#5cb870", "#4a9df0", "#6a6ae8", "#b57be8", "#f4f4f4", "#181818"]

            function commit(next) { past = past.concat([shapes]); future = []; shapes = next }
            function undo() { if (past.length) { future = future.concat([shapes]); shapes = past[past.length - 1]; past = past.slice(0, -1) } }
            function redo() { if (future.length) { past = past.concat([shapes]); shapes = future[future.length - 1]; future = future.slice(0, -1) } }
            function bounds(sh) {
                const xs = sh.pts.map(p => p.x), ys = sh.pts.map(p => p.y)
                let x0 = Math.min(...xs), x1 = Math.max(...xs), y0 = Math.min(...ys), y1 = Math.max(...ys)
                if (sh.kind === "text") { x1 = x0 + sh.text.length * sh.w * 3.5; y1 = y0 + sh.w * 7 }
                if (sh.kind === "number") { x0 -= 16; y0 -= 16; x1 += 16; y1 += 16 }
                return { x0: x0 - 8, y0: y0 - 8, x1: x1 + 8, y1: y1 + 8 }
            }
            function hit(x, y) {
                for (let i = shapes.length - 1; i >= 0; i--) {
                    const b = bounds(shapes[i])
                    if (x >= b.x0 && x <= b.x1 && y >= b.y0 && y <= b.y1) return i
                }
                return -1
            }
            function commitText() {
                if (typing && note.text !== "")
                    commit(shapes.concat([{ kind: "text", pts: [typing], ink: String(ink), w: weight, text: note.text }]))
                typing = null
                shade.forceActiveFocus()
            }
            function pickColour(x, y) {
                const k = frozen.sourceSize.width / width
                picker.command = ["python3", "-c",
                    "import sys\nf=open(sys.argv[1],'rb')\nf.readline()\nw,h=map(int,f.readline().split())\nf.readline()\n"
                    + "x=min(w-1,int(sys.argv[2]));y=min(h-1,int(sys.argv[3]))\nf.seek((y*w+x)*3,1)\nprint('#%02x%02x%02x'%tuple(f.read(3)))",
                    root.dir + "/qs-freeze-" + modelData.name + ".ppm", String(Math.round(x * k)), String(Math.round(y * k))]
                picker.running = true
            }
            Process {
                id: picker
                stdout: StdioCollector { id: picked }
                onExited: {
                    const c = picked.text.trim()
                    if (/^#[0-9a-f]{6}$/.test(c)) { win.ink = c; Quickshell.execDetached(["wl-copy", "--", c]) }
                }
            }

            readonly property bool keys: root.active && !typing
            Shortcut { sequence: "Ctrl+Z"; enabled: win.keys; onActivated: win.undo() }
            Shortcut { sequences: ["Ctrl+Shift+Z", "Ctrl+Y"]; enabled: win.keys; onActivated: win.redo() }
            Shortcut { sequence: "Ctrl+S"; enabled: win.keys; onActivated: win.confirm("save") }
            Shortcut { sequences: ["Return", "Enter"]; enabled: win.keys; onActivated: win.confirm("copy") }
            Shortcut { sequences: ["Escape", "X"]; enabled: win.keys; onActivated: root.cancel() }

            property bool armed: root.active
            onArmedChanged: {
                if (armed) {
                    hasSel = false; dragging = false; tool = "cursor"
                    shapes = []; past = []; future = []; live = null; typing = null; hideMarks = false
                }
            }

            function corners() {
                return [[selX, selY], [selX + selW, selY], [selX + selW, selY + selH], [selX, selY + selH]]
            }
            function confirm(kind) {
                if (!hasSel || selW < 8 || selH < 8 || root.capturing) return
                commitText()
                // grim wants unscaled pixels (Settings > Appearance > UI scale)
                const f = Number(Quickshell.env("QT_SCALE_FACTOR")) || 1
                root.pendingGeom = Math.round(modelData.x + selX * f) + "," + Math.round(modelData.y + selY * f) + " "
                                 + Math.round(selW * f) + "x" + Math.round(selH * f)
                root.pendingKind = kind
                root.capturing = true
                grabDelay.restart()
            }

            // the frozen screen, then redactions, then drawings
            Image {
                id: frozen
                anchors.fill: parent
                cache: false
                visible: root.active
                source: root.active ? "file://" + root.dir + "/qs-freeze-" + win.modelData.name + ".ppm" : ""
            }
            Repeater {
                model: win.hideMarks ? [] : win.shapes.concat(win.live ? [win.live] : []).filter(x => x.kind === "pixelate")
                delegate: ShaderEffectSource {
                    required property var modelData
                    readonly property var a: modelData.pts[0]
                    readonly property var b: modelData.pts[modelData.pts.length - 1]
                    readonly property real k: frozen.sourceSize.width / Math.max(1, win.width)
                    x: Math.min(a.x, b.x); y: Math.min(a.y, b.y)
                    width: Math.abs(b.x - a.x); height: Math.abs(b.y - a.y)
                    sourceItem: frozen
                    sourceRect: Qt.rect(x, y, width, height)
                    textureSize: Qt.size(Math.max(1, width / 14), Math.max(1, height / 14))
                    smooth: false
                }
            }
            Canvas {
                id: sketch
                anchors.fill: parent
                visible: root.active && !win.hideMarks
                Connections {
                    target: win
                    function onShapesChanged() { sketch.requestPaint() }
                    function onLiveChanged() { sketch.requestPaint() }
                }
                onPaint: {
                    const c = getContext("2d")
                    c.reset()
                    if (win.hasSel) { c.beginPath(); c.rect(win.selX, win.selY, win.selW, win.selH); c.clip() }
                    c.lineCap = "round"; c.lineJoin = "round"
                    let n = 0
                    for (const s of win.live ? win.shapes.concat([win.live]) : win.shapes) {
                        if (s.kind === "pixelate") continue
                        const p = s.pts, a = p[0], b = p[p.length - 1]
                        c.strokeStyle = s.ink; c.fillStyle = s.ink
                        c.lineWidth = s.kind === "highlighter" ? s.w * 6 : s.w
                        c.globalAlpha = s.kind === "highlighter" ? 0.35 : 1
                        c.beginPath()
                        if (s.kind === "text") {
                            c.font = "bold " + (s.w * 6) + "px sans-serif"; c.textBaseline = "top"
                            c.fillText(s.text, a.x, a.y)
                        } else if (s.kind === "number") {
                            n++
                            c.arc(a.x, a.y, 10 + s.w, 0, Math.PI * 2); c.fill()
                            c.fillStyle = s.ink === "#f4f4f4" || s.ink === "#e8c440" ? "#181818" : "#ffffff"
                            c.font = "bold " + (10 + s.w) + "px sans-serif"; c.textAlign = "center"; c.textBaseline = "middle"
                            c.fillText(String(n), a.x, a.y); c.textAlign = "start"
                        } else if (s.kind === "rect") {
                            c.rect(a.x, a.y, b.x - a.x, b.y - a.y); c.stroke()
                        } else if (s.kind === "ellipse") {
                            c.ellipse(Math.min(a.x, b.x), Math.min(a.y, b.y), Math.abs(b.x - a.x), Math.abs(b.y - a.y)); c.stroke()
                        } else if (s.kind === "arrow") {
                            const r = Math.atan2(b.y - a.y, b.x - a.x), h = 10 + s.w * 2
                            c.moveTo(a.x, a.y); c.lineTo(b.x, b.y)
                            c.moveTo(b.x - h * Math.cos(r - 0.5), b.y - h * Math.sin(r - 0.5)); c.lineTo(b.x, b.y)
                            c.lineTo(b.x - h * Math.cos(r + 0.5), b.y - h * Math.sin(r + 0.5)); c.stroke()
                        } else {
                            c.moveTo(a.x, a.y); for (const q of p) c.lineTo(q.x, q.y); c.stroke()
                        }
                    }
                }
            }

            Item {
                id: shade
                visible: !root.capturing
                anchors.fill: parent
                focus: true
                opacity: root.active ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.panel(120); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }

                // dim everything, leave the selection clear
                Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.4; visible: !win.hasSel }
                Rectangle { visible: win.hasSel; color: "#000000"; opacity: 0.4
                            x: 0; y: 0; width: parent.width; height: win.selY }
                Rectangle { visible: win.hasSel; color: "#000000"; opacity: 0.4
                            x: 0; y: win.selY + win.selH; width: parent.width; height: parent.height - y }
                Rectangle { visible: win.hasSel; color: "#000000"; opacity: 0.4
                            x: 0; y: win.selY; width: win.selX; height: win.selH }
                Rectangle { visible: win.hasSel; color: "#000000"; opacity: 0.4
                            x: win.selX + win.selW; y: win.selY; width: parent.width - x; height: win.selH }

                // whole-screen mode: highlight the screen
                G2Rect {
                    anchors.fill: parent
                    anchors.margins: 6
                    visible: root.mode === "screen"
                    color: "transparent"
                    radius: Theme.r(14)
                    border.width: 3
                    border.color: Colors.wallAccent
                }

                // Selection: drag a new area, drag a corner to resize, drag inside to move.
                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    cursorShape: Qt.CrossCursor
                    property string dragMode: "new"
                    property real ax: 0
                    property real ay: 0
                    property real ox: 0
                    property real oy: 0

                    function cornerAt(mx, my) {
                        const cs = win.corners()
                        for (let k = 0; k < 4; k++) {
                            if (Math.abs(mx - cs[k][0]) <= 18 && Math.abs(my - cs[k][1]) <= 18) return k
                        }
                        return -1
                    }

                    onPressed: (m) => {
                        if (root.mode !== "region") return
                        win.dragging = true
                        if (win.hasSel) {
                            const k = cornerAt(m.x, m.y)
                            if (k >= 0) {
                                const o = win.corners()[(k + 2) % 4]
                                ax = o[0]; ay = o[1]
                                dragMode = "corner"
                                return
                            }
                            if (m.x >= win.selX && m.x <= win.selX + win.selW
                                    && m.y >= win.selY && m.y <= win.selY + win.selH) {
                                ox = m.x - win.selX; oy = m.y - win.selY
                                dragMode = "move"
                                return
                            }
                        }
                        dragMode = "new"
                        ax = m.x; ay = m.y
                        win.hasSel = false
                        win.selX = m.x; win.selY = m.y; win.selW = 0; win.selH = 0
                    }
                    onPositionChanged: (m) => {
                        if (!pressed || root.mode !== "region") return
                        if (dragMode === "move") {
                            win.selX = Math.max(0, Math.min(width - win.selW, m.x - ox))
                            win.selY = Math.max(0, Math.min(height - win.selH, m.y - oy))
                            return
                        }
                        const x = Math.max(0, Math.min(width, m.x))
                        const y = Math.max(0, Math.min(height, m.y))
                        win.selX = Math.min(ax, x); win.selY = Math.min(ay, y)
                        win.selW = Math.abs(x - ax); win.selH = Math.abs(y - ay)
                        win.hasSel = true
                    }
                    onReleased: {
                        win.dragging = false
                        if (win.selW < 8 || win.selH < 8) win.hasSel = false
                    }
                    onDoubleClicked: win.confirm("copy")
                    enabled: win.tool === "cursor"
                    onClicked: {
                        if (root.mode === "screen") { win.selX = 0; win.selY = 0; win.selW = width; win.selH = height; win.hasSel = true }
                    }
                }

                // annotation input: active for every tool except the area cursor
                MouseArea {
                    anchors.fill: parent
                    enabled: win.hasSel && win.tool !== "cursor"
                    cursorShape: win.tool === "move" ? Qt.SizeAllCursor : Qt.CrossCursor
                    property int grabbed: -1
                    property point from
                    property var before: []
                    onPressed: m => {
                        win.commitText()
                        if (m.x < win.selX || m.y < win.selY || m.x > win.selX + win.selW || m.y > win.selY + win.selH) return
                        const at = { x: m.x, y: m.y }
                        const t = win.tool
                        if (t === "text") { win.typing = at; note.text = ""; Qt.callLater(() => note.forceActiveFocus()) }
                        else if (t === "number") win.commit(win.shapes.concat([{ kind: t, pts: [at], ink: String(win.ink), w: win.weight }]))
                        else if (t === "picker") win.pickColour(m.x, m.y)
                        else if (t === "eraser") { const i = win.hit(m.x, m.y); if (i >= 0) win.commit(win.shapes.filter((x, j) => j !== i)) }
                        else if (t === "move") { grabbed = win.hit(m.x, m.y); from = Qt.point(m.x, m.y); before = win.shapes }
                        else win.live = { kind: t, pts: [at], ink: String(win.ink), w: win.weight }
                    }
                    onPositionChanged: m => {
                        if (grabbed >= 0) {
                            const dx = m.x - from.x, dy = m.y - from.y
                            win.shapes = before.map((s, i) => i !== grabbed ? s
                                : Object.assign({}, s, { pts: s.pts.map(p => ({ x: p.x + dx, y: p.y + dy })) }))
                            return
                        }
                        if (!win.live) return
                        const free = win.live.kind === "pen" || win.live.kind === "highlighter"
                        const pts = free ? win.live.pts.concat([{ x: m.x, y: m.y }]) : [win.live.pts[0], { x: m.x, y: m.y }]
                        win.live = Object.assign({}, win.live, { pts: pts })
                    }
                    onReleased: {
                        if (grabbed >= 0) { win.past = win.past.concat([before]); win.future = []; grabbed = -1 }
                        if (win.live && win.live.pts.length > 1) win.commit(win.shapes.concat([win.live]))
                        win.live = null
                    }
                }
                TextInput {
                    id: note
                    visible: !!win.typing
                    x: win.typing ? win.typing.x : 0; y: win.typing ? win.typing.y : 0
                    color: win.ink; font.pixelSize: win.weight * 6; font.bold: true
                    onAccepted: win.commitText()
                    Keys.onEscapePressed: { win.typing = null; shade.forceActiveFocus() }
                }

                // ── Ropes: one from each screen corner to the matching selection corner ──
                Canvas {
                    id: ropeLayer
                    anchors.fill: parent
                    visible: win.hasSel
                    property var ropes: []
                    property bool seeded: false
                    readonly property int segs: 14

                    onVisibleChanged: seeded = false

                    function anchorPoints() {
                        return [[0, 0], [width, 0], [width, height], [0, height]]
                    }
                    function seed() {
                        const a = anchorPoints()
                        const b = win.corners()
                        const all = []
                        for (let k = 0; k < 4; k++) {
                            const pts = []
                            for (let i = 0; i <= segs; i++) {
                                const t = i / segs
                                const x = a[k][0] + (b[k][0] - a[k][0]) * t
                                const y = a[k][1] + (b[k][1] - a[k][1]) * t
                                pts.push({ x: x, y: y, px: x, py: y })
                            }
                            all.push(pts)
                        }
                        ropes = all
                        seeded = true
                    }
                    function step() {
                        const a = anchorPoints()
                        const b = win.corners()
                        for (let k = 0; k < 4; k++) {
                            const p = ropes[k]
                            const dist = Math.sqrt((b[k][0] - a[k][0]) * (b[k][0] - a[k][0])
                                                   + (b[k][1] - a[k][1]) * (b[k][1] - a[k][1]))
                            const seg = Math.max(1, dist * 1.1 / segs)
                            for (let i = 1; i < segs; i++) {
                                const q = p[i]
                                const vx = (q.x - q.px) * 0.985
                                const vy = (q.y - q.py) * 0.985
                                q.px = q.x; q.py = q.y
                                q.x += vx
                                q.y += vy + 0.55
                            }
                            p[0].x = a[k][0]; p[0].y = a[k][1]; p[0].px = a[k][0]; p[0].py = a[k][1]
                            p[segs].x = b[k][0]; p[segs].y = b[k][1]; p[segs].px = b[k][0]; p[segs].py = b[k][1]
                            for (let it = 0; it < 14; it++) {
                                for (let i = 0; i < segs; i++) {
                                    const p0 = p[i]
                                    const p1 = p[i + 1]
                                    const dx = p1.x - p0.x
                                    const dy = p1.y - p0.y
                                    const d = Math.sqrt(dx * dx + dy * dy) || 0.0001
                                    if (d <= seg) continue
                                    const diff = (d - seg) / d
                                    const w0 = i === 0 ? 0 : 1
                                    const w1 = i + 1 === segs ? 0 : 1
                                    const wt = w0 + w1
                                    if (wt === 0) continue
                                    p0.x += dx * diff * w0 / wt
                                    p0.y += dy * diff * w0 / wt
                                    p1.x -= dx * diff * w1 / wt
                                    p1.y -= dy * diff * w1 / wt
                                }
                            }
                        }
                    }

                    onPaint: {
                        const c = getContext("2d")
                        c.clearRect(0, 0, width, height)
                        if (!win.hasSel) return
                        if (!seeded) seed()
                        step()
                        step()
                        c.lineCap = "round"
                        c.lineJoin = "round"
                        for (let k = 0; k < 4; k++) {
                            const p = ropes[k]
                            c.strokeStyle = Colors.wallAccent
                            c.beginPath()
                            c.moveTo(p[0].x, p[0].y)
                            for (let i = 1; i <= segs; i++) c.lineTo(p[i].x, p[i].y)
                            c.globalAlpha = 0.18
                            c.lineWidth = 7
                            c.stroke()
                            c.globalAlpha = 0.9
                            c.lineWidth = 2.2
                            c.stroke()
                        }
                        // pins on the screen corners, grab handles on the selection corners
                        const a = anchorPoints()
                        const b = win.corners()
                        c.globalAlpha = 1
                        for (let k = 0; k < 4; k++) {
                            c.fillStyle = Colors.label2
                            c.beginPath(); c.arc(a[k][0], a[k][1], 5, 0, Math.PI * 2); c.fill()
                            c.fillStyle = Colors.wallAccent
                            c.beginPath(); c.arc(b[k][0], b[k][1], 8, 0, Math.PI * 2); c.fill()
                            c.fillStyle = Colors.bg
                            c.beginPath(); c.arc(b[k][0], b[k][1], 3.2, 0, Math.PI * 2); c.fill()
                        }
                    }

                    Timer {
                        interval: 16
                        repeat: true
                        running: win.hasSel && root.active && !root.capturing && (win.tool === "cursor")
                        onTriggered: ropeLayer.requestPaint()
                    }
                }

                // selection frame + size badge
                G2Rect {
                    visible: win.hasSel
                    x: win.selX; y: win.selY; width: win.selW; height: win.selH
                    color: "transparent"
                    radius: Theme.r(3)
                    border.width: 2
                    border.color: Colors.wallAccent
                }
                G2Rect {
                    visible: win.hasSel
                    height: 26; radius: Theme.r(13)
                    width: sizeText.implicitWidth + 24
                    color: Colors.bg
                    x: Math.max(8, Math.min(parent.width - width - 8, win.selX))
                    y: win.selY > 40 ? win.selY - 34 : win.selY + 8
                    Text {
                        id: sizeText
                        anchors.centerIn: parent
                        text: Math.round(win.selW) + " × " + Math.round(win.selH)
                        color: Colors.fg
                        font.family: Appearance.font; font.pixelSize: 12
                    }
                }

                // hint before you start dragging
                G2Rect {
                    visible: !win.hasSel && !win.dragging
                    anchors.centerIn: parent
                    height: 40; radius: Theme.r(20)
                    width: hint.implicitWidth + 36
                    color: Colors.bg
                    Text {
                        id: hint
                        anchors.centerIn: parent
                        text: root.mode === "region" ? "Drag to select an area  -  Esc to cancel"
                                                     : "Click to capture this screen  -  Esc to cancel"
                        color: Colors.fg
                        font.family: Appearance.font; font.pixelSize: 13
                    }
                }

                // top toolbar: mode switch
                SlideSurface { target: toolbar; edge: "top"; glass: false }

                G2Rect {
                    id: toolbar
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: !BarSettings.slide ? 28 : toolbar.away || win.dragging ? -80 : 0 }
                    property bool away: true
                    Component.onCompleted: Qt.callLater(() => toolbar.away = false)
                    Behavior on anchors.topMargin { NumberAnimation { duration: Motion.panel(300); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
                    width: toolRow.implicitWidth + 16
                    height: 52; radius: Theme.r(26)
                    color: "transparent"
                    FloatSurface { fill: M3.surfaceContainerHigh; glass: false; radius: Theme.r(26) }
                    opacity: win.dragging || (BarSettings.slide && toolbar.away) ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: Motion.panel(300); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
                    Row {
                        id: toolRow
                        anchors.centerIn: parent
                        spacing: 6
                        Repeater {
                            model: ["region", "screen"]
                            delegate: Btn {
                                required property string modelData
                                icon: modelData; sel: root.mode === modelData
                                onHit: { root.mode = modelData; win.hasSel = false }
                            }
                        }
                        Btn { icon: "close"; onHit: root.cancel() }
                    }
                }

                // toolbar under the selection
                Rectangle {
                    id: tools
                    visible: win.hasSel && !win.dragging
                    width: toolRow2.implicitWidth + 16
                    height: 46; radius: Theme.circle(height)
                    color: Surface.fill(M3.surfaceContainer)
                    border.width: 1; border.color: M3.outlineVariant
                    scale: Math.min(1, (parent.width - 16) / Math.max(1, width))
                    x: Math.max(8 - width * (1 - scale) / 2,
                                Math.min(parent.width - width * (1 + scale) / 2 - 8, win.selX + win.selW / 2 - width / 2))
                    y: win.selY + win.selH + 84 < parent.height ? win.selY + win.selH + 12
                       : win.selY > 84 ? win.selY - height - 40 : parent.height - height - 40
                    MouseArea { anchors.fill: parent }        // clicks on the bar never draw

                    Row {
                        id: toolRow2
                        anchors.centerIn: parent
                        height: 32
                        spacing: 2
                        Repeater {
                            model: ["cursor", "move", "pen", "arrow", "rect", "ellipse", "text", "number", "pixelate", "highlighter", "eraser", "picker"]
                            delegate: Btn {
                                required property string modelData
                                icon: modelData; sel: win.tool === modelData
                                onHit: { win.commitText(); win.tool = modelData }
                            }
                        }
                        Divider {}
                        Repeater {
                            model: win.inks
                            delegate: Item {
                                id: dot
                                required property string modelData
                                width: 22; height: 32
                                Rectangle {
                                    anchors.centerIn: parent; width: 20; height: 20; radius: 10; color: "transparent"
                                    border.width: Qt.colorEqual(win.ink, dot.modelData) ? 2 : 0; border.color: M3.surfaceText
                                }
                                Rectangle { anchors.centerIn: parent; width: 14; height: 14; radius: 7; color: dot.modelData }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.ink = dot.modelData }
                            }
                        }
                        Divider {}
                        Item {                      // line / text size
                            width: 32; height: 32
                            Rectangle { anchors.centerIn: parent; width: 22; height: 22; radius: 11; color: "transparent"
                                        border.width: 1.5; border.color: M3.surfaceText }
                            Rectangle { anchors.centerIn: parent; width: win.weight * 2; height: width; radius: width / 2; color: M3.surfaceText }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: win.weight = win.weight === 2 ? 3 : win.weight === 3 ? 6 : 2 }
                        }
                        Divider {}
                        Btn { icon: "undo"; dim: !win.past.length; onHit: win.undo() }
                        Btn { icon: "redo"; dim: !win.future.length; onHit: win.redo() }
                        Divider {}
                        Btn { icon: "ocr"; onHit: win.confirm("ocr") }
                        Btn { icon: "math"; onHit: win.confirm("math") }
                        Btn { icon: win.hideMarks ? "eye-off" : "eye"; onHit: win.hideMarks = !win.hideMarks }
                        Divider {}
                        Btn { label: "Save"; outlined: true; onHit: win.confirm("save") }
                        Btn { label: "Copy"; primary: true; onHit: win.confirm("copy") }
                    }
                }
                Text {
                    visible: tools.visible
                    anchors.horizontalCenter: tools.horizontalCenter
                    y: tools.y + tools.height + 8
                    text: "Enter copy    Ctrl+S save    Ctrl+Z undo    Esc close"
                    color: "#e8e8e8"; style: Text.Outline; styleColor: "#000000"
                    font.family: M3.font; font.pixelSize: 11
                }
            }
        }
    }
}
