// CornerDock.qml - a surface flowing out of a screen corner, with optional G2 transitions.
import QtQuick
import QtQuick.Shapes
import "../core"
import "../core/G2Curve.js" as G2Curve

Item {
    id: cd
    property string corner: "tr"
    property real bodyW: 0
    property real bodyH: 0
    // Allow callers such as the bar to match their own panel opacity / tint.
    property color surfaceColor: Surface.fill(Theme.cBg)
    property bool g2: true
    property real g2Smoothing: 0.6
    readonly property real c: 24
    readonly property real r: Theme.r(30)
    width: bodyW + c
    height: bodyH + c

    readonly property string classicPath: {
        function n(v) { return Math.round(v * 1000) / 1000 }
        return "M 0 0 L " + n(width) + " 0 L " + n(width) + " " + n(height)
            + " C " + n(width) + " " + n(height - c * 0.6) + " " + n(width - c * 0.4) + " " + n(height - c) + " " + n(width - c) + " " + n(height - c)
            + " L " + n(c + r) + " " + n(height - c)
            + " C " + n(c + r * 0.4) + " " + n(height - c) + " " + n(c) + " " + n(height - c - r * 0.4) + " " + n(c) + " " + n(height - c - r)
            + " L " + n(c) + " " + n(c)
            + " C " + n(c) + " " + n(c * 0.4) + " " + n(c * 0.6) + " 0 0 0 Z"
    }

    readonly property string g2Path: {
        var path = "M 0 0 L " + width + " 0 L " + width + " " + height
        path += G2Curve.quarterPath(width, height, 0, -1, -1, 0, c, g2Smoothing)
        path += " L " + (c + r) + " " + (height - c)
        path += G2Curve.quarterPath(c + r, height - c, -1, 0, 0, -1, r, g2Smoothing)
        path += " L " + c + " " + c
        path += G2Curve.quarterPath(c, c, 0, -1, -1, 0, c, g2Smoothing)
        return path + " Z"
    }

    Item {
        id: skin
        anchors.fill: parent
        layer.enabled: Glass.active
        layer.smooth: true
        layer.mipmap: true
        layer.textureSize: Qt.size(width * 2, height * 2)
        layer.effect: GlassEffect {
            flushEdge: Qt.vector4d(cd.corner[1] === "l", cd.corner[0] === "t", cd.corner[1] === "r", cd.corner[0] === "b")
        }
    Shape {                                       // drawn for top-right, mirrored for the others
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        transform: Scale {
            origin.x: cd.width / 2; origin.y: cd.height / 2
            xScale: cd.corner[1] === "l" ? -1 : 1
            yScale: cd.corner[0] === "b" ? -1 : 1
        }
        ShapePath {
            fillColor: cd.surfaceColor
            strokeWidth: -1
            PathSvg { path: cd.g2 ? cd.g2Path : cd.classicPath }
        }
    }
    }
}
