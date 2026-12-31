// Wi-Fi strength fan: the dot plus up to three arcs.
import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: s
    property int level: 0                   // 0..100
    property color color: "white"
    readonly property int bars: level >= 70 ? 3 : level >= 45 ? 2 : level >= 20 ? 1 : 0
    readonly property color faint: Qt.rgba(color.r, color.g, color.b, 0.25)
    width: 24
    height: 24

    Rectangle { x: 10.25; y: 16.75; width: 3.5; height: 3.5; radius: 1.75; color: s.color }

    component Arc: ShapePath {
        id: arc
        property real r: 5
        strokeWidth: 2.2
        fillColor: "transparent"
        capStyle: ShapePath.RoundCap
        PathAngleArc {
            centerX: 12; centerY: 18.5
            radiusX: arc.r; radiusY: arc.r
            startAngle: -135; sweepAngle: 90
        }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        Arc { r: 5.5;  strokeColor: s.bars >= 1 ? s.color : s.faint }
        Arc { r: 10;   strokeColor: s.bars >= 2 ? s.color : s.faint }
        Arc { r: 14.5; strokeColor: s.bars >= 3 ? s.color : s.faint }
    }
}
