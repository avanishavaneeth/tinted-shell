.pragma library
// The drift at the bottom of the screen: one height per COL pixels. Plain functions.
var COL = 10
// One flat palette for every piece of snow.
var SNOW = "#f4f8fc"
var SNOW_EDGE = "#c3d0de"
var INK = "#4a5563"
var ACCENT = "#8fa3b8"
var MAX = 132
// One visible fresh layer for every six minutes of active snowfall.
var LAYER_INTERVAL_MS = 6 * 60 * 1000
var LAYER_HEIGHT = 3.2
var FINE_SNOW_RATE = 0.0025

function create(width) {
    var h = []
    for (var i = 0; i <= Math.ceil(width / COL); i++) h.push(0)
    return h
}
function at(h, x) {
    var i = Math.round(x / COL)
    return i >= 0 && i < h.length ? h[i] : 0
}
// how high column i may get: uneven, so a full drift still has hills
function cap(i) { return MAX * (0.84 + 0.10 * Math.sin(i * 0.11) + 0.06 * Math.sin(i * 0.37 + 2)) }
// drop `amount` px at x, spread over the neighbours
function add(h, x, amount) {
    var c = Math.round(x / COL)
    for (var d = -3; d <= 3; d++) {
        var i = c + d
        if (i >= 0 && i < h.length) h[i] = Math.max(h[i], Math.min(cap(i), h[i] + amount * (1 - Math.abs(d) / 4)))
    }
}
// steady snowfall: a few random drops, about `rate` px per second over the whole width
function drift(h, dt, rate) {
    var drops = Math.ceil(h.length / 4 * dt * 4)
    for (var n = 0; n < drops; n++) add(h, Math.random() * h.length * COL, rate * (0.3 + Math.random() * 0.7))
}
function settle(h) {                       // steep sides slide down
    for (var i = 0; i < h.length - 1; i++) {
        var d = h[i] - h[i + 1]
        if (Math.abs(d) > 3) { var m = (Math.abs(d) - 3) / 2 * (d > 0 ? 1 : -1); h[i] -= m; h[i + 1] += m }
    }
}
// Add a coherent, slightly uneven blanket as a distinct snowfall layer.
function layer(h, amount) {
    for (var i = 0; i < h.length; i++) {
        var contour = 0.94 + 0.06 * Math.sin(i * 0.17 + 0.8)
        h[i] = Math.min(cap(i), h[i] + amount * contour)
    }
}
function melt(h, px) { for (var i = 0; i < h.length; i++) h[i] = Math.max(0, h[i] - px) }
function sweep(h, x, radius) {
    for (var i = 0; i < h.length; i++) {
        var d = Math.abs(i * COL - x)
        if (d < radius) h[i] *= 0.55 + 0.45 * d / radius
    }
}
function empty(h) { for (var i = 0; i < h.length; i++) if (h[i] > 0.5) return false; return true }

// ctx is a 2D canvas context, `base` its bottom edge. Snow is a soft mound;
// every other holiday is a heap of confetti bits in its own colours.
function draw(ctx, h, base, snow, colors) {
    if (snow) {
        // a smooth drift: average the columns, then shade it and light the crest
        var top = function (i) {
            var l = h[Math.max(0, i - 2)], a = h[Math.max(0, i - 1)], m = h[i]
            var z = h[Math.min(h.length - 1, i + 1)], r = h[Math.min(h.length - 1, i + 2)]
            return base - (l + 2 * a + 3 * m + 2 * z + r) / 9
        }
        var crest = function () {
            ctx.moveTo(0, top(0))
            for (var i = 0; i < h.length - 1; i++)
                ctx.quadraticCurveTo(i * COL, top(i), (i + 0.5) * COL, (top(i) + top(i + 1)) / 2)
            ctx.lineTo(h.length * COL, top(h.length - 1))
        }
        ctx.fillStyle = SNOW
        ctx.beginPath(); crest(); ctx.lineTo(h.length * COL, base + 2); ctx.lineTo(0, base + 2); ctx.closePath(); ctx.fill()
        ctx.strokeStyle = SNOW_EDGE
        ctx.lineWidth = 1
        ctx.beginPath(); crest(); ctx.stroke()
        return
    }
    for (var c = 0; c < h.length; c++) {
        for (var k = 0; k * 4 < h[c] - 1; k++) {
            var s = c * 31 + k * 17            // fixed scatter, so the heap does not shimmer
            ctx.fillStyle = colors[s % colors.length]
            ctx.save()
            ctx.translate(c * COL + (s % 7) - 3, base - k * 4 - 3)
            ctx.rotate((s % 13) / 13 * 3.14)
            ctx.fillRect(-4, -2.5, 8, 5)
            ctx.restore()
        }
    }
}

// ---- snowmen ------------------------------------------------------------------
// A ball is {x, y, r, vy, held, falling}; y is the height of its centre above the floor.
var RMIN = 14, RMAX = 58, BALLS = 15
var IMPACT_BURST_SPEED = 180
var LARGE_BALL_BURST_SPEED = 112
var LARGE_BALL_RADIUS = 42
var FAST_THROW_SPEED = 420
var GRAVITY = 900

function fill(h, level) { for (var i = 0; i < h.length; i++) h[i] = Math.max(h[i], Math.min(level, cap(i))) }

// Remove real snow from the footprint. Return removed cross-section area
// (depth × column width), which is the material available to enlarge the ball.
function press(h, x, radius, px) {
    if (!(radius > 0) || !(px > 0)) return 0
    var removedArea = 0
    var first = Math.max(0, Math.floor((x - radius) / COL))
    var last = Math.min(h.length - 1, Math.ceil((x + radius) / COL))
    for (var i = first; i <= last; i++) {
        var d = Math.abs(i * COL - x)
        var weight = Math.max(0, 1 - d / radius)
        if (weight <= 0) continue
        var available = Math.max(0, h[i] - 1.25)
        var taken = Math.min(available, px * weight)
        h[i] -= taken
        removedArea += taken * COL
    }
    return removedArea
}

function ball(x, y) {
    return {
        x: x, y: y, r: RMIN, vx: 0, vy: 0,
        held: false, falling: false,
        tx: x, ty: y,
        dragVx: 0, dragVy: 0,
        lastDragX: x, lastDragY: y, lastDragAt: 0,
        bounces: 0, wraps: 0, age: 0, mouseGrace: 0,
        onGround: false, fastThrown: false,
        landed: -9, born: -9
    }
}

// topmost ball under the pointer, or -1
function pick(balls, x, up) {
    for (var i = balls.length - 1; i >= 0; i--) {
        var dx = balls[i].x - x, dy = balls[i].y - up
        if (dx * dx + dy * dy <= balls[i].r * balls[i].r) return i
    }
    return -1
}

// Keep a short, smoothed sample of pointer velocity for a natural release.
function aim(b, x, up, nowMs) {
    var now = Number(nowMs) || Date.now()
    if (b.lastDragAt > 0) {
        var elapsed = Math.max(0.008, Math.min(0.08, (now - b.lastDragAt) / 1000))
        var vx = Math.max(-1900, Math.min(1900, (x - b.lastDragX) / elapsed))
        var vy = Math.max(-1200, Math.min(1200, (up - b.lastDragY) / elapsed))
        b.dragVx = b.dragVx * 0.34 + vx * 0.66
        b.dragVy = b.dragVy * 0.34 + vy * 0.66
    }
    b.lastDragX = x
    b.lastDragY = up
    b.lastDragAt = now
    b.tx = x
    b.ty = up
}

function release(balls, i, nowMs) {
    if (i < 0 || i >= balls.length) return
    var b = balls[i]
    var now = Number(nowMs) || Date.now()
    var sampleAge = b.lastDragAt > 0 ? (now - b.lastDragAt) / 1000 : 1
    var freshness = sampleAge > 0.14 ? 0.18 : (sampleAge > 0.07 ? 0.55 : 1)
    b.held = false
    b.falling = true
    b.vx = Math.max(-1500, Math.min(1500, b.dragVx * 0.72 * freshness))
    b.vy = Math.max(-900, Math.min(900, b.dragVy * 0.48 * freshness))
    b.bounces = 0
    b.wraps = 0
    b.onGround = false
    b.fastThrown = Math.abs(b.vx) >= FAST_THROW_SPEED
    b.age = 0
    b.mouseGrace = 0.42
    b.dragVx = 0
    b.dragVy = 0
}

// Drag over the snow to collect it. Growth is linear in material collected,
// not exponential in frame count or based on repeated cursor distance alone.
function move(balls, i, h, x, up) {
    var b = balls[i], ground = at(h, x)
    var rolling = up < ground + b.r * 1.8
    var dist = Math.abs(x - b.x)
    if (rolling && dist > 0.01 && b.r < RMAX) {
        var requested = Math.min(1.6, dist * 0.15)
        var collectedArea = press(h, x, Math.max(9, b.r * 0.88), requested)
        // The ball's cross-sectional area grows in proportion to snow removed.
        // A small compaction factor accounts for loose powder packing together.
        var radiusSquared = b.r * b.r + collectedArea * 1.3 / Math.PI
        b.r = Math.min(RMAX, Math.sqrt(radiusSquared))
        ground = at(h, x)
        up = ground + b.r
    } else if (rolling) {
        up = ground + b.r
    }
    b.x = x
    b.y = Math.max(b.r, up)
    b.falling = false
    b.vy = 0
}

// the held ball glides after the pointer
function follow(balls, i, h, dt) {
    var b = balls[i], k = 1 - Math.exp(-dt * 24)
    move(balls, i, h, b.x + (b.tx - b.x) * k, b.y + (b.ty - b.y) * k)
}
// what ball i would rest on: {y, under}
function support(balls, i, h) {
    var b = balls[i], best = { y: at(h, b.x) + b.r, under: null }
    for (var j = 0; j < balls.length; j++) {
        var o = balls[j]
        if (j === i || o.held || o.falling || o.y >= b.y) continue
        if (Math.abs(o.x - b.x) > o.r * 0.8) continue
        var y = o.y + o.r + b.r - 4                       // slight overlap for a deliberate stack
        if (y > best.y) best = { y: y, under: o }
    }
    return best
}
// Let completed figures rise/fall with a changing snowbed without bouncing.
function settleResting(balls, h) {
    var ordered = balls.slice().sort(function (a, b) { return a.y - b.y })
    for (var i = 0; i < ordered.length; i++) {
        var b = ordered[i]
        if (b.held || b.falling || b.onGround) continue
        var index = balls.indexOf(b)
        if (index >= 0) b.y = support(balls, index, h).y
    }
}
// A hard landing fractures a snowball into loose clumps and fine powder;
// a gentle placement settles cleanly without bouncing or rubbery after-jiggle.
function burst(b, particles) {
    if (!particles) return

    // Break the ball into many small snow clumps. Their combined deposit is
    // proportional to the ball's cross-sectional area, so a larger ball makes
    // a genuinely larger drift instead of merely producing bigger-looking dots.
    var count = Math.max(24, Math.min(96, Math.round(b.r * 1.25)))
    var totalArea = Math.PI * b.r * b.r * 0.94
    var depositPerFlake = totalArea / (count * COL * 4)
    for (var i = 0; i < count; i++) {
        var angle = Math.random() * Math.PI * 2
        var radius = Math.sqrt(Math.random()) * b.r * 0.62
        var radialX = Math.cos(angle), radialY = Math.sin(angle)
        var speed = 62 + Math.random() * (90 + Math.min(110, b.r * 1.1))
        var life = 9 + Math.random() * 3
        particles.push({
            x: b.x + radialX * radius,
            y: b.y + radialY * radius,
            vx: radialX * speed + (b.vx || 0) * 0.14 + (Math.random() - 0.5) * 42,
            vy: Math.max(24, radialY * speed + 74 + (b.vy || 0) * 0.04),
            r: 1.25 + Math.random() * 2.8,
            deposit: depositPerFlake * (0.72 + Math.random() * 0.56),
            life: life,
            maxLife: life,
            age: 0,
            bounces: 0
        })
    }

    // A brief fine-powder halo gives the fracture a soft, snowy edge. These
    // flecks are visual-only; the heavier clumps above carry the snow mass.
    for (var p = 0; p < 12; p++) {
        var puffLife = 0.32 + Math.random() * 0.28
        particles.push({
            x: b.x + (Math.random() - 0.5) * b.r * 1.3,
            y: b.y + (Math.random() - 0.5) * b.r * 0.6,
            vx: (Math.random() - 0.5) * 130 + (b.vx || 0) * 0.08,
            vy: 35 + Math.random() * 90,
            r: 1.0 + Math.random() * 2.2,
            deposit: 0,
            life: puffLife,
            maxLife: puffLife,
            age: 0,
            bounces: 0
        })
    }
}

// Snow clumps fall under gravity, bounce softly once, then merge into the
// height-field. Their deposited area builds an impact mound that can later be
// rolled into another ball or scattered by the pointer.
function stepBursts(particles, dt, h, width) {
    var active = false
    var changed = false
    var gravity = 620
    var screenWidth = Math.max(0, Number(width) || (h ? h.length * COL : 0))

    for (var i = particles.length - 1; i >= 0; i--) {
        var p = particles[i]
        p.age = (p.age || 0) + dt
        p.life -= dt

        if (p.deposit > 0 && h && h.length) {
            p.vy -= gravity * dt
            p.vx *= Math.exp(-1.28 * dt)
            p.vy *= Math.exp(-0.12 * dt)
            p.x += p.vx * dt
            p.y += p.vy * dt

            // Snow that reaches a screen edge loses some horizontal energy;
            // it does not disappear off-screen before it can join the drift.
            if (screenWidth > 0) {
                if (p.x < p.r) { p.x = p.r; p.vx = Math.abs(p.vx) * 0.32 }
                else if (p.x > screenWidth - p.r) { p.x = screenWidth - p.r; p.vx = -Math.abs(p.vx) * 0.32 }
            }

            var ground = at(h, p.x)
            if (p.y <= ground + p.r) {
                p.y = ground + p.r
                if (p.bounces < 1 && Math.abs(p.vy) > 74) {
                    p.vy = Math.abs(p.vy) * 0.13
                    p.vx *= 0.48
                    p.bounces++
                    active = true
                } else {
                    add(h, p.x, p.deposit)
                    changed = true
                    particles.splice(i, 1)
                    continue
                }
            } else if (p.age > 12) {
                add(h, p.x, p.deposit)
                changed = true
                particles.splice(i, 1)
                continue
            } else {
                active = true
            }
        } else {
            // Fine powder is deliberately short-lived and does not add mass.
            p.vy -= 430 * dt
            p.vx *= Math.exp(-1.65 * dt)
            p.vy *= Math.exp(-0.38 * dt)
            p.x += p.vx * dt
            p.y += p.vy * dt
            if (p.life <= 0) {
                particles.splice(i, 1)
                continue
            }
            active = true
        }

        if (p.life <= 0 && p.deposit > 0 && h && h.length) {
            add(h, p.x, p.deposit)
            changed = true
            particles.splice(i, 1)
            continue
        }
    }
    return active || particles.length > 0 || changed
}

// A moving pointer creates a small gust that scatters loose snow clumps.
// Coordinates here use the same upward-from-floor space as the physics.
function pushBursts(particles, x, up, radius, force, moveX, moveY) {
    if (!particles || radius <= 0 || force <= 0) return false
    var travel = Math.sqrt((moveX || 0) * (moveX || 0) + (moveY || 0) * (moveY || 0))
    var moveLength = Math.max(1, travel)
    var affected = false
    for (var i = 0; i < particles.length; i++) {
        var p = particles[i]
        if (!(p.deposit > 0)) continue
        var dx = p.x - x, dy = p.y - up
        var d = Math.sqrt(dx * dx + dy * dy)
        if (d > radius) continue
        var falloff = Math.pow(1 - d / radius, 1.35)
        var nx = d > 1 ? dx / d : (moveX ? -moveX / moveLength : (i % 2 ? 1 : -1))
        var ny = d > 1 ? dy / d : (moveY ? -moveY / moveLength : 0.35)
        p.vx += nx * force * falloff + (moveX || 0) / moveLength * Math.min(180, travel * 4) * falloff * 0.3
        p.vy += ny * force * falloff + (moveY || 0) / moveLength * Math.min(180, travel * 4) * falloff * 0.3
        // A gust keeps the snow loose for a little longer so it can drift
        // sideways and settle in a new place instead of teleporting.
        p.age = Math.max(0, (p.age || 0) - 0.18)
        affected = true
    }
    return affected
}

function drawBursts(ctx, particles, height) {
    ctx.save()
    for (var i = 0; i < particles.length; i++) {
        var p = particles[i]
        var alpha = Math.max(0, Math.min(1, p.life / p.maxLife))
        ctx.globalAlpha = alpha * 0.88
        ctx.fillStyle = SNOW
        ctx.beginPath()
        ctx.arc(p.x, height - p.y, p.r * (0.72 + 0.28 * alpha), 0, Math.PI * 2)
        ctx.fill()
    }
    ctx.restore()
}

// A hard vertical impact breaks into powder. A fast horizontal swipe gets one
// damped bounce, then can roll around the screen edge and burst on mouse contact.
function fall(balls, h, dt, now, particles, width, pointerX, pointerUp, pointerActive) {
    var moving = false

    function wrap(b) {
        if (!(width > 0)) return
        if (b.x < -b.r) { b.x = width + b.r; b.wraps++ }
        else if (b.x > width + b.r) { b.x = -b.r; b.wraps++ }
    }

    function hitsPointer(b) {
        if (!pointerActive || b.mouseGrace > 0 || b.age <= 0.18) return false
        if (Math.abs(b.vx) + Math.abs(b.vy) <= 135) return false
        var dx = Math.abs(b.x - pointerX)
        if (width > 0) dx = Math.min(dx, Math.abs(width - dx))
        var dy = b.y - pointerUp
        var hitRadius = b.r + 18
        return dx * dx + dy * dy <= hitRadius * hitRadius
    }

    for (var i = balls.length - 1; i >= 0; i--) {
        var b = balls[i]
        if (b.held) continue

        b.age = (b.age || 0) + dt
        b.mouseGrace = Math.max(0, (b.mouseGrace || 0) - dt)

        // Once a fast throw has bounced, let it skim over the ground with low
        // friction. This gives it enough momentum to wrap around the screen.
        if (b.onGround) {
            b.x += b.vx * dt
            wrap(b)
            b.vx *= Math.exp(-0.075 * dt)
            b.y = support(balls, i, h).y
            b.vy = 0
            if (hitsPointer(b)) {
                burst(b, particles)
                balls.splice(i, 1)
                continue
            }
            if (Math.abs(b.vx) < 45) {
                b.vx = 0
                b.onGround = false
                b.falling = false
            } else {
                moving = true
            }
            continue
        }

        var supportNow = support(balls, i, h)
        if (b.falling || b.y > supportNow.y + 0.5 || b.vy > 0 || Math.abs(b.vx) > 1) {
            if (Math.abs(b.vx) > 1) {
                b.x += b.vx * dt
                wrap(b)
                b.vx *= Math.exp(-0.18 * dt)
            }

            var s = support(balls, i, h)
            b.vy -= GRAVITY * dt
            b.y += b.vy * dt

            if (hitsPointer(b)) {
                burst(b, particles)
                balls.splice(i, 1)
                continue
            }

            if (b.y <= s.y) {
                var impactSpeed = Math.abs(b.vy)
                b.y = s.y
                if (Math.abs(b.vx) >= FAST_THROW_SPEED && b.bounces < 1) {
                    b.vy = Math.min(320, Math.max(120, impactSpeed * 0.22 + Math.abs(b.vx) * 0.20))
                    b.vx *= 0.72
                    b.bounces++
                    b.falling = true
                    moving = true
                } else if (b.fastThrown && b.bounces > 0 && Math.abs(b.vx) > 180) {
                    b.vy = 0
                    b.falling = false
                    b.onGround = true
                    moving = true
                } else if (impactSpeed >= (b.r >= LARGE_BALL_RADIUS ? LARGE_BALL_BURST_SPEED : IMPACT_BURST_SPEED)) {
                    burst(b, particles)
                    balls.splice(i, 1)
                    continue
                } else {
                    b.vy = 0
                    b.vx = 0
                    b.falling = false
                    b.landed = -9
                    // A gentle placement stays still; no elastic after-jiggle.
                    if (s.under) b.x = s.under.x
                }
            } else {
                moving = true
            }
        } else {
            b.vx = 0
            b.vy = 0
            b.y = supportNow.y
            b.falling = false
        }
    }
    return moving
}
// every column of two or more resting balls, bottom first; the top one is the head
function snowmen(balls, h) {
    var above = [], under = []
    for (var i = 0; i < balls.length; i++) under.push(balls[i].held ? null : support(balls, i, h).under)
    var out = []
    for (var t = 0; t < balls.length; t++) {
        if (balls[t].held || under.indexOf(balls[t]) >= 0) continue       // not a top ball
        var chain = [balls[t]], u = under[t]
        while (u) { chain.unshift(u); u = under[balls.indexOf(u)] }
        if (chain.length >= 2) out.push(chain)
    }
    return out
}
// What to draw: each snowman as one figure, every other ball on its own.
// Also stamps the moment a snowman is completed, for the face to pop in.
function figures(balls, h, now) {
    var men = snowmen(balls, h), used = [], out = []
    for (var m = 0; m < men.length; m++) {
        var head = men[m][men[m].length - 1]
        if (head.born < 0) head.born = now
        for (var j = 0; j < men[m].length; j++) used.push(men[m][j])
        out.push({ balls: men[m], man: true })
    }
    for (var i = 0; i < balls.length; i++) {
        var heads = men.some(function (c) { return c[c.length - 1] === balls[i] })
        if (!heads) balls[i].born = -9
        if (used.indexOf(balls[i]) < 0) out.push({ balls: [balls[i]], man: false })
    }
    return out
}
function easeOutBack(x) { x = Math.max(0, Math.min(1, x)); return 1 - Math.pow(1 - x, 3) }

// One figure. (ox, floor) is where the bottom ball's centre line meets the canvas floor;
// t is the time in seconds. All motion comes from t, so it is smooth at any frame rate.
function drawFigure(ctx, fig, ox, floor, t, look) {
    var parts = fig.balls, root = parts[0], n = parts.length
    var phase = (root.r * 7.3) % 6.28
    var still = parts[n - 1].held
    var breathe = still ? 0 : Math.sin(t * 2.0 + phase) * (fig.man ? 0.016 : 0)
    var sway = still || !fig.man ? 0 : Math.sin(t * 1.15 + phase) * 0.06
    var headFloat = still || !fig.man ? 0 : Math.sin(t * 2.15 + phase) * 1.3
    var base = floor - (root.y - root.r)                             // bottom of the figure

    function disc(x, y, r, fill) {
        ctx.fillStyle = fill
        ctx.beginPath()
        ctx.arc(x, y, r, 0, Math.PI * 2)
        ctx.fill()
    }
    function snowBall(x, y, r) {
        disc(x, y, r, SNOW)
        ctx.strokeStyle = SNOW_EDGE     // a thin edge keeps stacked balls apart
        ctx.lineWidth = 1
        ctx.beginPath(); ctx.arc(x, y, r - 0.5, 0, Math.PI * 2); ctx.stroke()
    }
    function stick(x0, y0, x1, y1) {
        ctx.strokeStyle = "#3c4046"; ctx.lineWidth = 2.4; ctx.lineCap = "round"
        ctx.beginPath(); ctx.moveTo(x0, y0); ctx.lineTo(x1, y1); ctx.stroke()
    }

    ctx.save()
    ctx.translate(ox, base)
    ctx.scale(1 + breathe, 1 - breathe)
    var pos = []
    for (var b = 0; b < n; b++) {
        var up = parts[b].y - (root.y - root.r)
        pos.push({ x: parts[b].x - root.x + sway * (up - root.r), y: -up - (b === n - 1 ? headFloat : 0), r: parts[b].r })
    }
    var man = fig.man, born = parts[n - 1].born
    var pop = man ? easeOutBack((t - born) / 0.45) : 0

    for (var c = 0; c < n; c++) {                   // flat balls
        var q = pos[c]
        snowBall(q.x, q.y, q.r)
    }
    if (man) {
        var head = pos[n - 1], k = head.r / 16
        // where the pointer is, seen from the face
        var dx = look ? look.x - (ox + head.x) : 0
        var dy = look ? look.y - (base + head.y) : 0
        var far = Math.sqrt(dx * dx + dy * dy)
        var reach = far > 0 ? Math.min(1, far / 90) : 0
        var lx = far > 0 ? dx / far * reach : 0, ly = far > 0 ? dy / far * reach : 0
        var amused = !!look && far < 170
        var blink = !amused && ((t + phase) % 3.6) < 0.13 ? 0.12 : 1

        ctx.save()
        ctx.translate(head.x, head.y)
        ctx.rotate(lx * 0.16 + Math.sin(t * 0.9 + phase) * 0.04)      // head tips toward you
        ctx.scale(pop, pop)
        var fx = lx * 2.4 * k, fy = ly * 1.8 * k                        // the face turns a little
        var eye = (amused ? 3.7 : 3.1) * k
        for (var e = -1; e <= 1; e += 2) {
            ctx.save(); ctx.translate(e * 5.4 * k + fx, -2.5 * k + fy); ctx.scale(1, blink)
            disc(0, 0, eye, INK)
            ctx.restore()
        }
        ctx.fillStyle = ACCENT                                          // tiny nose
        ctx.beginPath(); ctx.moveTo(fx - 1.6 * k, fy + 1 * k)
        ctx.lineTo(fx + lx * 5 * k, fy + 3 * k + ly * 3 * k + 1.5 * k); ctx.lineTo(fx + 1.6 * k, fy + 1 * k)
        ctx.closePath(); ctx.fill()
        if (amused) disc(fx, fy + 8.2 * k, 2.1 * k, INK)          // "ooh!"
        else {
            ctx.strokeStyle = INK; ctx.lineWidth = 1.3 * k; ctx.lineCap = "round"
            ctx.beginPath(); ctx.moveTo(fx - 3 * k, fy + 7 * k); ctx.quadraticCurveTo(fx, fy + 10 * k, fx + 3 * k, fy + 7 * k); ctx.stroke()
        }
        ctx.restore()

        var neck = head.y + head.r * 0.84, w = head.r * 0.78            // little scarf
        ctx.strokeStyle = ACCENT; ctx.lineCap = "round"; ctx.lineWidth = 4.5 * k * pop
        ctx.beginPath(); ctx.moveTo(head.x - w, neck - 2 * k); ctx.quadraticCurveTo(head.x, neck + 4 * k, head.x + w, neck - 2 * k); ctx.stroke()
        ctx.beginPath(); ctx.moveTo(head.x + w * 0.45, neck + k)
        ctx.lineTo(head.x + w * 0.6 + Math.sin(t * 2.2 + phase) * 1.5 * k, neck + 9 * k); ctx.stroke()
    }
    ctx.restore()
}

// the snow cap resting on the top edge of a card, with a small snowman near its right end
function drawCap(ctx, width, base, t) {
    var h = create(width)
    for (var i = 0; i < h.length; i++) {
        var edge = Math.min(1, Math.min(i, h.length - 1 - i) / 3)     // rounded ends
        h[i] = (9 + 3 * Math.sin(i * 0.45) + 2 * Math.sin(i * 0.19 + 2)) * (0.35 + 0.65 * edge)
    }
    var x = width * 0.72, a = ball(x, at(h, x) + 12), b = ball(x, 0)
    a.r = 17; b.r = 13
    b.y = a.y + a.r + b.r - 6
    b.born = -9
    draw(ctx, h, base, true, [])
    drawFigure(ctx, { balls: [a, b], man: true }, x, base, t)
}
