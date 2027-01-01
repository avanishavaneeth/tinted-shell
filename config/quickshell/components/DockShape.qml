// DockShape.qml - a surface that grows out of a screen edge: concave shoulders flow from the
// edge into rounded corners (the S curve). Place it over the body; it adds the shoulders itself.
import QtQuick
import QtQuick.Shapes
import "../core/G2Curve.js" as G2Curve
import "../core"

Item {
    id: d
    property string edge: "top"        // top | bottom | left | right
    property real bodyWidth: 100
    property real bodyHeight: 32
    property real shoulder: 10
    property real radius: 14
    property color color: "black"
    // Opt-in so existing Compact / SlideSurface callers retain their exact path.
    property bool g2: true
    property real g2Smoothing: 0.6
    property bool glass: true
    property real glassFill: BarSettings.panelAlpha
    property real glassFrost: 5
    readonly property bool glassOn: glass && Glass.active

    readonly property bool side: edge === "left" || edge === "right"
    width: bodyWidth + (side ? 0 : shoulder * 2)
    height: bodyHeight + (side ? shoulder * 2 : 0)

    // At UI scales such as 85% an edge can land between two screen pixels and show a hairline
    // of desktop. Carry the surface 2 px past the edge so it always meets the screen.
    Rectangle {
        visible: !d.glassOn
        color: d.color
        x: d.edge === "left" ? -2 : d.edge === "right" ? d.width : 0
        y: d.edge === "top" ? -2 : d.edge === "bottom" ? d.height : 0
        width: d.side ? 2 : d.width
        height: d.side ? d.height : 2
    }

    Item {
        anchors.fill: parent
        layer.enabled: d.glassOn
        layer.smooth: true
        layer.mipmap: true
        layer.textureSize: Qt.size(width * 2, height * 2)
        layer.effect: GlassEffect {
            fillAlpha: Math.max(0.05, d.glassFill)
            frost: d.glassFrost
            flushEdge: Qt.vector4d(d.edge === "left", d.edge === "top", d.edge === "right", d.edge === "bottom")
        }
        Shape {
            id: s
            // always drawn docked to the top, then turned to the wanted edge
            readonly property real w: d.side ? d.height : d.width
            readonly property real h: d.side ? d.width : d.height
            readonly property real c: d.shoulder
            readonly property real r: Math.max(0, Math.min(d.radius, h - c, w / 2 - c))
            readonly property string classicPath: {
                function n(v) { return Math.round(v * 1000) / 1000 }
                return "M 0 0"
                    + " C " + n(c * 0.6) + " 0 " + n(c) + " " + n(c * 0.4) + " " + n(c) + " " + n(c)
                    + " L " + n(c) + " " + n(h - r)
                    + " C " + n(c) + " " + n(h - r * 0.4) + " " + n(c + r * 0.4) + " " + n(h) + " " + n(c + r) + " " + n(h)
                    + " L " + n(w - c - r) + " " + n(h)
                    + " C " + n(w - c - r * 0.4) + " " + n(h) + " " + n(w - c) + " " + n(h - r * 0.4) + " " + n(w - c) + " " + n(h - r)
                    + " L " + n(w - c) + " " + n(c)
                    + " C " + n(w - c) + " " + n(c * 0.4) + " " + n(w - c * 0.6) + " 0 " + n(w) + " 0"
                    + " L 0 0 Z"
            }
            // A continuous corner starts earlier than a circular one of the same look.
            readonly property real gr: Math.max(0, Math.min(d.radius * 1.3, h - c, w / 2 - c))
            readonly property string g2Path: {
                var path = "M 0 0"
                path += G2Curve.quarterPath(0, 0, 1, 0, 0, 1, c, d.g2Smoothing)
                path += " L " + c + " " + (h - gr)
                path += G2Curve.quarterPath(c, h - gr, 0, 1, 1, 0, gr, d.g2Smoothing)
                path += " L " + (w - c - gr) + " " + h
                path += G2Curve.quarterPath(w - c - gr, h, 1, 0, 0, -1, gr, d.g2Smoothing)
                path += " L " + (w - c) + " " + c
                path += G2Curve.quarterPath(w - c, c, 0, -1, 1, 0, c, d.g2Smoothing)
                return path + " L 0 0 Z"
            }
            width: w
            height: h
            anchors.centerIn: parent
            rotation: d.edge === "bottom" ? 180 : d.edge === "left" ? -90 : d.edge === "right" ? 90 : 0
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: d.color
                strokeWidth: -1
                PathSvg { path: d.g2 ? s.g2Path : s.classicPath }
            }
        }
    }
}
