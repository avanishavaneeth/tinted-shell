.pragma library
// galaxy.js - all the drawing for the network galaxy. No timers and no state:
// the panel calls these only when something changes.

var TILT = 0.72       // 1 = seen from straight above
var ARMS = 3
var TWIST = 3.0       // how far each arm winds, in radians

function rgba(c, a) {
    return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + a + ")"
}
var WHITE = { r: 0.93, g: 0.94, b: 1 }

function reach(w, h) { return Math.max(60, Math.min(w / 2 - 44, (h / 2 - 30) / TILT)) }
function project(w, h, a, r) { return { x: w / 2 + Math.cos(a) * r, y: h / 2 + Math.sin(a) * r * TILT } }

// Networks are spaced evenly round the orbit (frac 0..1); stronger signal = closer to the core.
function place(w, h, frac, signal, spin) {
    var s = Math.max(0, Math.min(100, signal || 0))
    return project(w, h, -1.25 + frac * Math.PI * 2 + spin, reach(w, h) * (0.56 + (100 - s) / 100 * 0.44))
}

// Push apart dots that landed too close, and keep them clear of the centre icon.
function spread(pts, w, h) {
    var MIN = 46, cx = w / 2, cy = h / 2
    for (var pass = 0; pass < 30; pass++) {
        for (var i = 0; i < pts.length; i++) {
            var a = pts[i]
            for (var j = i + 1; j < pts.length; j++) {
                var b = pts[j], dx = b.x - a.x, dy = b.y - a.y, d = Math.sqrt(dx * dx + dy * dy)
                if (d >= MIN) continue
                var ux = d ? dx / d : 1, uy = d ? dy / d : 0, push = (MIN - d) / 2
                a.x -= ux * push; a.y -= uy * push; b.x += ux * push; b.y += uy * push
            }
            var ox = a.x - cx, oy = a.y - cy, od = Math.sqrt(ox * ox + oy * oy) || 1
            if (od < 82) { a.x = cx + ox / od * 82; a.y = cy + oy / od * 82 }
            if (Math.abs(a.x - cx) < 104 && a.y > cy + 32 && a.y < cy + 80) a.y = cy + 80
            a.x = Math.max(24, Math.min(w - 24, a.x))
            a.y = Math.max(34, Math.min(h - 24, a.y))
        }
    }
    return pts
}

function overlaps(box, list) {
    return list.some(function (t) { return box.x < t.x + t.w && box.x + box.w > t.x && box.y < t.y + t.h && box.y + box.h > t.y })
}

// Cut a name to fit a pixel width.
function fit(c, text, max) {
    if (c.measureText(text).width <= max) return text
    while (text.length > 1 && c.measureText(text + "…").width > max) text = text.slice(0, -1)
    return text + "…"
}

// Fixed pseudo-random numbers, so the stars never jump between repaints.
function rnd(n) { var x = Math.sin(n * 127.1 + 311.7) * 43758.5453; return x - Math.floor(x) }

function disc(c, x, y, r, color) { c.beginPath(); c.arc(x, y, r, 0, Math.PI * 2); c.fillStyle = color; c.fill() }

function glow(c, x, y, r, color, alpha) {
    var g = c.createRadialGradient(x, y, 0, x, y, r)
    g.addColorStop(0, rgba(color, alpha))
    g.addColorStop(1, rgba(color, 0))
    disc(c, x, y, r, g)
}

function ease(p) { return p * p * p * (p * (p * 6 - 15) + 10) }       // soft start, soft landing
function clamp(v) { return Math.max(0, Math.min(1, v)) }

// The few extra dots born from one connection. p runs 0 -> 1 as it forms, back to 0 when lost.
function bloom(c, q, p, accent) {
    glow(c, q.x, q.y, 20 + 40 * ease(p), accent, 0.22 * ease(p))
    for (var i = 0; i < 36; i++) {
        var b = ease(clamp(p * 1.8 - rnd(i + 7000) * 0.8))      // each dot has its own birth moment
        if (b <= 0) continue
        var a = i * 2.39996, R = (20 + Math.sqrt((i + 0.5) / 36) * 34) * (0.5 + 0.5 * b)
        disc(c, q.x + Math.cos(a) * R, q.y + Math.sin(a) * R * TILT, 1.2 * b, rgba(accent, 0.6 * b))
    }
}

// life: 0 = nothing connected (sparse), 1 = connected (full). blooms: [{ x, y, p }]
function space(c, full, w, h, spin, accent, corner, life, blooms) {
    c.clearRect(0, 0, full, h)
    c.save()
    c.beginPath(); c.roundedRect(0, 0, full, h, corner, corner); c.clip()
    c.fillStyle = "#090b16"; c.fillRect(0, 0, full, h)
    c.fillStyle = rgba(accent, 0.05); c.fillRect(0, 0, full, h)

    var i
    for (i = 0; i < 60; i++)                                    // far dots
        disc(c, rnd(i) * full, rnd(i + 500) * h, 0.4 + rnd(i + 900) * 0.7, rgba(WHITE, 0.15 + rnd(i + 40) * 0.45))

    var R = reach(w, h)
    var alive = ease(life)
    glow(c, w / 2, h / 2, R * 1.05, accent, 0.05 + 0.07 * alive)
    c.lineWidth = 1
    for (i = 0; i < 3; i++) {                                   // orbits: the closer, the stronger
        c.save(); c.translate(w / 2, h / 2); c.scale(1, TILT)
        c.beginPath(); c.arc(0, 0, R * (0.56 + i * 0.22), 0, Math.PI * 2)
        c.restore()
        c.strokeStyle = rgba(accent, 0.2 - i * 0.05); c.stroke()
    }
    for (i = 0; i < 300; i++) {                                 // two quiet spiral arms
        var born = clamp((0.35 + 0.65 * alive - rnd(i + 1500)) * 8)
        if (born <= 0) continue
        var t = (Math.floor(i / 2) + 0.5) / 150
        var a = (i % 2) * Math.PI + t * TWIST + (rnd(i + 3000) - 0.5) * 0.3 + spin
        var p = project(w, h, a, R * (0.12 + t * 0.92) + (rnd(i + 4000) - 0.5) * 12)
        disc(c, p.x, p.y, (0.7 + rnd(i + 5000) * 0.6) * born, rgba(accent, (0.55 - t * 0.35) * born))
    }
    for (i = 0; i < blooms.length; i++) bloom(c, blooms[i], blooms[i].p, accent)
    glow(c, w / 2, h / 2, 60, WHITE, 0.1 + 0.08 * alive)
    c.restore()
}

function circle(c, x, y, r, color, width, from, to) {
    c.beginPath(); c.arc(x, y, r, from, to)
    c.strokeStyle = color; c.lineWidth = width; c.stroke()
}

// s: { nodes, pos, view, hoverId, openId, busyId, errorId, grown, lift, busyAngle, font, accent, error }
// Networks are plain dots with their names. The selected one is the biggest.
function networks(c, w, h, s) {
    c.clearRect(0, 0, w, h)
    c.lineCap = "round"
    c.textAlign = "center"
    var cx = s.view / 2, cy = h / 2, order = []
    var taken = [{ x: cx - 46, y: cy - 46, w: 92, h: 92 },     // keep names off the computer icon
                 { x: cx - 92, y: cy + 46, w: 184, h: 22 }]     // and off the text under it

    for (var i = 0; i < s.nodes.length; i++) {
        var d = s.nodes[i], p = s.pos[i]
        var hov = d.id === s.hoverId, sel = d.id === s.openId
        var color = d.id === s.errorId ? s.error : (sel || d.connected) ? s.accent : WHITE
        var r = (sel ? 11 : d.connected ? 7.5 : 4.5) + (sel ? 0 : 2.5 * (s.lift[d.id] || 0))   // grows smoothly on hover

        var link = ease(s.grown[d.id] || 0)
        if (link > 0) {                                          // the link from the core
            c.beginPath(); c.moveTo(cx, cy)
            c.lineTo(cx + (p.x - cx) * link, cy + (p.y - cy) * link)
            c.strokeStyle = rgba(s.accent, 0.75); c.lineWidth = 1.5; c.stroke()
            for (var m = 1; m < 24; m++)                         // names must not sit on the line
                taken.push({ x: cx + (p.x - cx) * link * m / 24 - 3, y: cy + (p.y - cy) * link * m / 24 - 3, w: 6, h: 6 })
        }
        if (sel || d.connected) glow(c, p.x, p.y, r * 3.2, color, 0.5)
        disc(c, p.x, p.y, r, rgba(color, 1))
        if (sel) circle(c, p.x, p.y, r + 6, rgba(s.accent, 1), 2, 0, Math.PI * 2)
        if (d.id === s.busyId) circle(c, p.x, p.y, r + 11, rgba(s.accent, 1), 2, s.busyAngle, s.busyAngle + 1.8)
        var pad = sel ? r + 8 : r + 2                             // include the ring
        taken.push({ x: p.x - pad, y: p.y - pad, w: pad * 2, h: pad * 2 })
        order.push({ d: d, p: p, r: r, rank: sel ? 3 : hov ? 2 : d.connected ? 1 : 0 })
    }

    // Names: a place is used only if it is completely free. Returns the boxes it drew.
    order.sort(function (a, b) { return b.rank - a.rank })
    var labels = []
    for (var k = 0; k < order.length; k++) {
        var o = order[k], p2 = o.p
        c.font = (o.rank === 3 ? "bold 13px " : "11px ") + '"' + s.font + '"'
        var name = fit(c, o.d.name, 140)
        var bw = Math.ceil(c.measureText(name).width) + 16, bh = o.rank === 3 ? 22 : 19
        var box = null
        for (var far = 0; far <= 90 && !box; far += 9) {          // step further out until there is room
            var g = o.r + (o.rank === 3 ? 11 : 5) + far
            var spots = [[-bw / 2, -g - bh], [-bw / 2, g], [g, -bh / 2], [-g - bw, -bh / 2],
                         [g * 0.7, -g * 0.7 - bh], [-g * 0.7 - bw, -g * 0.7 - bh], [g * 0.7, g * 0.7], [-g * 0.7 - bw, g * 0.7]]
            for (var n = 0; n < spots.length && !box; n++) {
                var t = { x: p2.x + spots[n][0], y: p2.y + spots[n][1], w: bw, h: bh }
                if (t.x >= 2 && t.x + bw <= s.view - 2 && t.y >= 2 && t.y + bh <= h - 2 && !overlaps(t, taken)) box = t
            }
        }
        if (!box) continue                                       // never draw on top of something
        taken.push(box); labels.push(box)
        c.beginPath(); c.roundedRect(box.x, box.y, bw, bh, 9, 9) // backing, so nothing shows through the text
        c.fillStyle = "rgba(14,16,30,0.92)"; c.fill()
        c.textBaseline = "middle"
        c.fillStyle = o.rank === 3 ? rgba(s.accent, 1) : rgba(WHITE, o.rank > 0 ? 1 : 0.8)
        c.fillText(name, box.x + bw / 2, box.y + bh / 2)
    }
    return labels
}
