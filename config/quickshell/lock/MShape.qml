// MShape.qml - Material-style shapes drawn from a radius function. soften: 0 = shape, 1 = circle.
import QtQuick
import QtQuick.Shapes

Item {
    id: m
    property string kind: "circle"
    property color color: "white"
    property real soften: 0
    // changing kind morphs smoothly from the old outline to the new one
    property string from: "circle"
    property string to: "circle"
    property real mix: 1
    onKindChanged: { from = to; to = kind; morph.restart() }
    Component.onCompleted: { from = kind; to = kind }
    NumberAnimation { id: morph; target: m; property: "mix"; from: 0; to: 1; duration: 700; easing.type: Easing.InOutCubic }

    function radius(name, t) {
        const lobes = { circle: [0, 0], cookie4: [4, .2], cookie6: [6, .13], cookie9: [9, .09],
                        cookie12: [12, .08], clover: [4, .36], sunny: [8, .17], burst: [12, .24] }
        if (name === "oval") {
            const a = t - Math.PI / 4
            return 0.76 / Math.hypot(0.76 * Math.cos(a), Math.sin(a))
        }
        const sides = { triangle: 3, square: 4, pentagon: 5 }[name]
        if (sides) {
            const step = 2 * Math.PI / sides, half = Math.cos(step / 2)
            const a = (t + (sides === 4 ? Math.PI / 4 : 0)) % step - step / 2
            return 0.8 * half / Math.cos(a) + 0.1 * (1 + half)
        }
        const p = lobes[name] || lobes.circle
        return 1 - p[1] * (1 - Math.cos(p[0] * t)) / 2
    }
    readonly property var points: {
        const out = [], R = Math.min(width, height) / 2
        for (let i = 0; i <= 144; i++) {
            const t = i / 144 * 2 * Math.PI
            let r = radius(from, t) * (1 - mix) + radius(to, t) * mix
            r = (r + (1 - r) * soften) * R
            out.push(Qt.point(width / 2 + r * Math.sin(t), height / 2 - r * Math.cos(t)))
        }
        return out
    }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillColor: m.color
            PathPolyline { path: m.points }
        }
    }
}
