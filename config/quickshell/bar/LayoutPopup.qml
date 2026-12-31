// LayoutPopup.qml - layout-switch toast that rises from the bottom of the screen, centred, so it
// sits straight across from the middle of the bar. With the bar at the bottom it rises from the
// bar's inner edge instead. Auto-dismisses in ~2.5 s and updates in place (no duplicate windows)
// when the layout changes again quickly. Fill the screen with its parent.
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import "../core"
import "../components"

Item {
    id: root
    property string layoutName: ""
    property string barPos: "top"           // left | right | top | bottom
    property int barSize: 42                // bar thickness, to clear a bottom bar
    property color accent: Theme.cOnWallAccent
    property color fg: Theme.cFg
    property color bg: Theme.alpha(Theme.cBg, 0.92)
    property real scaleFactor: 1.0

    property bool showing: false
    property string currentLayout: ""
    property string layoutKey: "dwindle"
    visible: showing
    z: 200

    // the screen edge it grows from: the very bottom, or just above a bottom bar
    readonly property real floor: (parent ? parent.height : 0) - (barPos === "bottom" ? barSize : 0)
    // slide look: joined to that edge. Otherwise it floats a little above it.
    readonly property real restY: floor - height - (BarSettings.slide ? 0 : 12)

    x: Math.round(((parent ? parent.width : 0) - width) / 2)
    y: showing ? restY : floor
    width: card.implicitWidth
    height: card.implicitHeight
    readonly property bool busy: slideAnim.running || fadeAnim.running
    opacity: showing ? 1 : 0
    Behavior on y { NumberAnimation { id: slideAnim; duration: Motion.bar(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
    Behavior on opacity {
        NumberAnimation { id: fadeAnim; duration: Motion.bar(300); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel }
    }

    function show(name) {
        if (!name) return
        const pretty = prettyName(name)
        currentLayout = pretty
        layoutKey = name.toLowerCase()
        showing = true
        hideTimer.restart()
    }
    function hide() { showing = false }

    Timer {
        id: hideTimer
        interval: 2500
        onTriggered: root.showing = false
    }

    function prettyName(raw) {
        const k = (raw || "").toLowerCase()
        if (k.indexOf("dwindle") >= 0) return "Dwindle"
        if (k.indexOf("master") >= 0) return "Master"
        if (k.indexOf("scroll") >= 0) return "Scrolling"
        if (k.indexOf("monocle") >= 0 || k.indexOf("max") >= 0) return "Monocle"
        return raw ? raw.charAt(0).toUpperCase() + raw.slice(1) : ""
    }

    layer.enabled: BarSettings.shadows && !BarSettings.slide
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowBlur: 0.55
        shadowHorizontalOffset: 0
        shadowVerticalOffset: 2
        shadowColor: Qt.rgba(0, 0, 0, 0.35)
        shadowOpacity: Surface.shadowOpacity
    }

    DockShape {
        visible: BarSettings.slide
        edge: "bottom"
        // Keep the bar's layout popup on the same smooth G2/S-curve profile.
        g2: true
        g2Smoothing: 0.82
        x: -shoulder
        bodyWidth: card.width
        bodyHeight: card.height
        color: root.bg
    }

    Rectangle {
        id: card
        implicitWidth: row.implicitWidth + 28
        implicitHeight: Math.round(36 * root.scaleFactor)
        radius: Theme.circle(height)
        color: BarSettings.slide ? "transparent" : root.bg
        border.width: BarSettings.slide ? 0 : Preferences.bw(Surface.borderWidth)
        border.color: Surface.border

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 10

            Item {
                Layout.preferredWidth: 22 * root.scaleFactor
                Layout.preferredHeight: 18 * root.scaleFactor
                Layout.alignment: Qt.AlignVCenter
                Loader {
                    anchors.centerIn: parent
                    scale: root.scaleFactor
                    sourceComponent: {
                        const k = root.layoutKey
                        if (k.indexOf("master") >= 0) return masterComp
                        if (k.indexOf("scroll") >= 0) return scrollComp
                        if (k.indexOf("monocle") >= 0 || k.indexOf("max") >= 0) return monocleComp
                        return dwindleComp
                    }
                }
            }

            Text {
                text: root.currentLayout
                color: root.fg
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: Math.round(13 * root.scaleFactor)
                font.bold: true
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }

    Component {
        id: dwindleComp
        Item {
            width: 20; height: 16
            Rectangle { x: 0; y: 0; width: 9; height: 7; radius: 1.5; color: root.accent; opacity: 0.95 }
            Rectangle { x: 11; y: 0; width: 9; height: 7; radius: 1.5; color: root.accent; opacity: 0.55 }
            Rectangle { x: 0; y: 9; width: 9; height: 7; radius: 1.5; color: root.accent; opacity: 0.55 }
            Rectangle { x: 11; y: 9; width: 9; height: 7; radius: 1.5; color: root.accent; opacity: 0.35 }
        }
    }
    Component {
        id: masterComp
        Item {
            width: 20; height: 16
            Rectangle { x: 0; y: 0; width: 11; height: 16; radius: 1.5; color: root.accent; opacity: 0.95 }
            Rectangle { x: 13; y: 0; width: 7; height: 7; radius: 1.5; color: root.accent; opacity: 0.55 }
            Rectangle { x: 13; y: 9; width: 7; height: 7; radius: 1.5; color: root.accent; opacity: 0.35 }
        }
    }
    Component {
        id: scrollComp
        Item {
            width: 22; height: 16
            Rectangle { x: 0; y: 2; width: 6; height: 12; radius: 1.5; color: root.accent; opacity: 0.35 }
            Rectangle { x: 8; y: 0; width: 6; height: 16; radius: 1.5; color: root.accent; opacity: 0.95 }
            Rectangle { x: 16; y: 2; width: 6; height: 12; radius: 1.5; color: root.accent; opacity: 0.55 }
        }
    }
    Component {
        id: monocleComp
        Item {
            width: 18; height: 16
            Rectangle {
                anchors.fill: parent
                radius: 2
                color: root.accent
                opacity: 0.9
            }
        }
    }
}
