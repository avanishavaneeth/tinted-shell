// GlassEffect.qml - use as a layer effect:  layer.effect: GlassEffect {}
// It bends the wallpaper behind the surface (not application windows).
import Quickshell
import QtQuick
import "../core"

ShaderEffect {
    id: fx
    property var source                                   // supplied by the layer
    property var wall: picture
    property vector4d flushEdge: Qt.vector4d(0, 0, 0, 0)

    readonly property real fillAlpha: Math.max(0.05, BarSettings.panelAlpha)
    readonly property real bevel: Math.max(6, Math.min(22, Math.min(width, height) * 0.38))
    readonly property real bend: bevel * 1.7
    readonly property real frost: 5
    readonly property real dispersion: 0.09
    readonly property color rimColor: Qt.tint("#ffffff", Theme.alpha(M3.primary, 0.3))
    readonly property size surfSize: Qt.size(width, height)
    property size screenSize: Qt.size(1920, 1080)
    readonly property size wallSize: Qt.size(Math.max(1, picture.implicitWidth), Math.max(1, picture.implicitHeight))
    property rect place: Qt.rect(0, 0, 1, 1)
    readonly property vector4d area: Qt.vector4d(place.x, place.y, place.width, place.height)

    fragmentShader: Qt.resolvedUrl("../assets/shaders/glass.frag.qsb")

    Image {
        id: picture
        visible: false
        asynchronous: true
        source: Glass.wallpaper ? "file://" + encodeURI(Glass.wallpaper).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
        sourceSize.width: 2560        // sharp enough for HiDPI screens
        smooth: true
        mipmap: true
    }

    // Where this surface sits on the screen: window position (from its anchors) + position inside it.
    function locate() {
        const win = fx.QsWindow.window
        if (!win || !win.screen) return
        const sw = win.screen.width, sh = win.screen.height
        const a = win.anchors, m = win.margins
        const wx = !a ? 0 : a.left ? m.left : a.right ? sw - win.width - m.right : (sw - win.width) / 2
        const wy = !a ? 0 : a.top ? m.top : a.bottom ? sh - win.height - m.bottom : (sh - win.height) / 2
        const p = fx.mapToItem(null, 0, 0), q = fx.mapToItem(null, fx.width, fx.height)
        const r = Qt.rect(wx + p.x, wy + p.y, q.x - p.x, q.y - p.y)
        if (screenSize.width !== sw || screenSize.height !== sh) screenSize = Qt.size(sw, sh)
        if (Math.abs(r.x - place.x) > 0.5 || Math.abs(r.y - place.y) > 0.5
                || Math.abs(r.width - place.width) > 0.5 || Math.abs(r.height - place.height) > 0.5)
            place = r
    }
    Timer { interval: 16; repeat: true; running: fx.visible; triggeredOnStart: true; onTriggered: fx.locate() }
}
