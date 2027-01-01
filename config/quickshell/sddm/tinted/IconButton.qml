// A drawn icon (no icon font needed on the login screen) with its name on hover.
import QtQuick
import QtQuick.Shapes

Item {
    id: b
    property string path            // 24x24 line drawing
    property string name
    property color ink: "white"
    property color tip: "black"
    property bool below: false      // show the name under the button (for buttons at the top)
    signal tapped()
    width: 40; height: 40
    MShape {
        anchors.fill: parent; kind: "circle"; color: b.ink
        opacity: area.containsMouse ? 0.26 : 0.10
        Behavior on opacity { NumberAnimation { duration: 180 } }
    }
    Shape {
        anchors.centerIn: parent; width: 24; height: 24
        preferredRendererType: Shape.CurveRenderer
        scale: area.pressed ? 0.85 : area.containsMouse ? 1.1 : 1
        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
        ShapePath {
            strokeColor: b.ink; strokeWidth: 2; fillColor: "transparent"
            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
            PathSvg { path: b.path }
        }
    }
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: b.below ? b.height + 14 : -height - 14
        width: label.implicitWidth + 20; height: 28; radius: 14
        color: b.tip
        opacity: area.containsMouse ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Text { id: label; anchors.centerIn: parent; text: b.name; color: b.ink; font.pixelSize: 13 }
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.tapped() }
}
