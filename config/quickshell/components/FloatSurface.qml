// FloatSurface.qml - the card behind a panel when Slide is off. Put it inside the panel's card
// (and make that card transparent). It sits behind the content, so it moves and scales with it.
import QtQuick
import QtQuick.Effects
import "../core"

Item {
    id: f
    property color fill: Theme.cBg
    property bool glass: true
    property real radius: parent ? parent.radius : Theme.r(28)

    anchors.fill: parent
    z: -1
    visible: Motion.dock < 1
    opacity: 1 - Motion.dock

    // two shadows: a wide soft one for height, a tight one for a crisp edge
    RectangularShadow {
        anchors.fill: parent
        visible: BarSettings.shadows
        radius: f.radius
        blur: 44
        offset.y: 14
        color: Qt.rgba(0, 0, 0, Math.min(0.34, 0.45 * BarSettings.panelAlpha))
    }
    RectangularShadow {
        anchors.fill: parent
        visible: BarSettings.shadows
        radius: f.radius
        blur: 8
        offset.y: 2
        color: Qt.rgba(0, 0, 0, Math.min(0.18, 0.24 * BarSettings.panelAlpha))
    }
    G2Rect {
        anchors.fill: parent
        radius: f.radius
        glass: f.glass
        color: Surface.fill(f.fill)
        border.width: 1
        border.color: Theme.alpha(Theme.cFg, 0.12)
    }
}
