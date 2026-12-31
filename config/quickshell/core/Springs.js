.pragma library
// Material 3 spring tokens turned into Qt bezier splines, so plain (interruptible) Behaviors
// move like real springs. "Spatial" springs (position, size) settle with a hint of overshoot;
// "effects" springs (colour, opacity) are critically damped and never overshoot.
var TOKENS = {
    fast:       { z: 0.9, k: 1400 },
    spatial:    { z: 0.9, k: 700 },
    fastFx:     { z: 1.0, k: 3800 },
    fx:         { z: 1.0, k: 1600 }
}

// position (0 → 1) and velocity of a unit-mass spring at time t (seconds)
function at(z, k, t) {
    var w = Math.sqrt(k)
    if (z >= 1) {
        var e = Math.exp(-w * t)
        return [1 - e * (1 + w * t), w * w * t * e]
    }
    var wd = w * Math.sqrt(1 - z * z), d = Math.exp(-z * w * t)
    return [1 - d * (Math.cos(wd * t) + z * w / wd * Math.sin(wd * t)),
            d * (w * w / wd) * Math.sin(wd * t)]
}

// seconds until the spring is within 0.5 % of its target for good
function settle(z, k) {
    var last = 0
    for (var t = 0; t < 2; t += 0.002)
        if (Math.abs(1 - at(z, k, t)[0]) > 0.005) last = t
    return last + 0.002
}

var cache = {}
function get(name) {
    if (cache[name]) return cache[name]
    var s = TOKENS[name] || TOKENS.spatial
    var T = settle(s.z, s.k), n = 10, curve = []
    for (var i = 0; i < n; i++) {
        var u0 = Math.pow(i / n, 1.4), u1 = Math.pow((i + 1) / n, 1.4), h = (u1 - u0) / 3
        var a = at(s.z, s.k, u0 * T), b = at(s.z, s.k, u1 * T)
        var end = i === n - 1
        var y1 = end ? 1 : b[0]
        curve.push(u0 + h, a[0] + a[1] * T * h,
                   u1 - h, y1 - (end ? 0 : b[1] * T * h),
                   end ? 1 : u1, y1)
    }
    cache[name] = { ms: Math.round(T * 1000), curve: curve }
    return cache[name]
}
function ms(name) { return get(name).ms }
function curve(name) { return get(name).curve }
