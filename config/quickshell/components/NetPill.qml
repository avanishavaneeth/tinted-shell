// Small labelled toggle / action used in a row's drawer.
import QtQuick
import "../core"
import "../components"

Rectangle {
    id: pill
    property string icon
    property string label
    property color fillColor: M3.a(M3.surfaceText, 0.08)
    property color textColor: M3.surfaceText
    signal clicked()

    width: content.implicitWidth + 28
    height: 38
    radius: ma.pressed ? Theme.r(10) : Theme.circle(height)
    color: fillColor
    scale: ma.pressed ? 0.95 : 1
    Behavior on radius { NetSpring { token: "fast" } }
    Behavior on scale { NetSpring { token: "fast" } }
    Behavior on width { NetSpring { token: "fast" } }
    Behavior on color { ColorAnimation { duration: Motion.ms(120) } }

    Row {
        id: content
        anchors.centerIn: parent
        spacing: 7
        LineIcon { name: pill.icon; size: 15; color: pill.textColor; anchors.verticalCenter: parent.verticalCenter }
        Text {
            text: pill.label
            color: pill.textColor
            font.family: Appearance.font
            font.pixelSize: M3.labelSize
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    MouseArea { id: ma; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: pill.clicked() }
}
