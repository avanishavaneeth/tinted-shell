// The inward curve of the Hug bar design. turn 0 fills the top-left of its square, then clockwise.
import QtQuick
import QtQuick.Shapes

Shape {
    id: hugShape
    property real size: 16
    property color color: "black"
    property int turn: 0
    width: size; height: size
    visible: size > 0
    rotation: turn
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        fillColor: hugShape.color
        strokeColor: "transparent"
        strokeWidth: -1
        startX: 0; startY: 0
        PathLine { x: hugShape.size; y: 0 }
        PathArc { x: 0; y: hugShape.size; radiusX: hugShape.size; radiusY: hugShape.size; direction: PathArc.Counterclockwise }
        PathLine { x: 0; y: 0 }
    }
}
