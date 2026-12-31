// WaterJiggle.qml - a damped squash and stretch, like a drop of water that was nudged.
//   transform: WaterJiggle { id: j; target: someItem }     then j.poke(6)   (6 = pixels)
// Only runs after poke(), so it costs nothing while idle. Off unless the Water glass style is on.
import QtQuick
import "../core"

Scale {
    id: j
    property Item target
    property point centre: target ? Qt.point(target.width / 2, target.height / 2) : Qt.point(0, 0)
    property size extent: target ? Qt.size(target.width, target.height) : Qt.size(1, 1)
    property real t: 1          // 0 = just nudged, 1 = at rest
    property real pixels: 0

    // two and a half wobbles that die away and end exactly at rest
    readonly property real wave: t >= 1 ? 0 : Math.sin(t * Math.PI * 5) * Math.exp(-2.6 * t) * (1 - t)

    origin.x: centre.x
    origin.y: centre.y
    // wider while shorter, so it keeps its volume
    xScale: 1 + wave * pixels / Math.max(1, extent.width)
    yScale: 1 - wave * pixels / Math.max(1, extent.height)

    property NumberAnimation run: NumberAnimation {
        target: j; property: "t"; from: 0; to: 1
        duration: Motion.panel(1100)
    }
    function poke(px) {
        if (!Motion.water) return
        if (run.running && t < 0.3) return     // do not restart while the first swing is still on
        pixels = px
        run.restart()
    }
}
