.pragma library

// Build one 90-degree corner whose curvature eases into and out of straight edges.
// The construction mirrors G2Rect.squircle(): two cubic transitions and, unless
// smoothing is 1, a short circular section between them. `extent` is the distance
// travelled along each tangent axis, so callers can preserve their existing layout.
function _n(value) {
    var rounded = Math.round(value * 1000) / 1000
    if (Math.abs(rounded) < 0.0005) rounded = 0
    return String(rounded)
}

function _point(x, y, tx, ty, ux, uy, alongT, alongU) {
    return [x + alongT * tx + alongU * ux, y + alongT * ty + alongU * uy]
}

function _pair(point) {
    return _n(point[0]) + " " + _n(point[1])
}

function quarterPath(x, y, tx, ty, ux, uy, extent, smoothing) {
    if (!(extent > 0)) return ""

    var sm = Math.max(0, Math.min(1, smoothing))
    var radius = extent / (1 + sm)
    var rad = Math.PI / 180
    var arcMeasure = 90 * (1 - sm)
    var arcLength = Math.sin(arcMeasure / 2 * rad) * radius * Math.SQRT2
    var alpha = (90 - arcMeasure) / 2
    var p34 = radius * Math.tan(alpha / 2 * rad)
    var beta = 45 * sm
    var c = p34 * Math.cos(beta * rad)
    var d = c * Math.tan(beta * rad)
    var b = (extent - arcLength - c - d) / 3
    var a = 2 * b
    var ab = a + b
    var abc = a + b + c
    var bc = b + c

    var p1 = _point(x, y, tx, ty, ux, uy, a, 0)
    var p2 = _point(x, y, tx, ty, ux, uy, ab, 0)
    var join = _point(x, y, tx, ty, ux, uy, abc, d)
    var path = " C " + _pair(p1) + " " + _pair(p2) + " " + _pair(join)

    var arcEnd = join
    if (arcLength > 0.001) {
        var sweep = tx * uy - ty * ux >= 0 ? 1 : 0
        var arcX = arcLength * (tx + ux)
        var arcY = arcLength * (ty + uy)
        path += " a " + _n(radius) + " " + _n(radius) + " 0 0 " + sweep
            + " " + _n(arcX) + " " + _n(arcY)
        arcEnd = [join[0] + arcX, join[1] + arcY]
    }

    var p4 = [arcEnd[0] + d * tx + c * ux, arcEnd[1] + d * ty + c * uy]
    var p5 = [arcEnd[0] + d * tx + bc * ux, arcEnd[1] + d * ty + bc * uy]
    var p6 = [arcEnd[0] + d * tx + abc * ux, arcEnd[1] + d * ty + abc * uy]
    path += " C " + _pair(p4) + " " + _pair(p5) + " " + _pair(p6)
    return path
}
