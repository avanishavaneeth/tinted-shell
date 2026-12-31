// Round icon button. Reacts on press (not release), morphs toward a squircle while held
// (Material 3 Expressive) and shows a short label after the pointer rests on it.
import QtQuick
import "../core"
import "../components"

Item {
    id: b
    property string icon: ""
    property string tip: ""
    property bool selected: false
    property bool danger: false
    property bool tonal: false
    property bool spinning: false
    property real turn: 0                    // resting rotation, e.g. an opened cog
    property color tint: M3.surfaceText
    property real size: 38
    signal clicked()

    implicitWidth: size
    implicitHeight: size

    Rectangle {
        anchors.fill: parent
        radius: ma.pressed ? Theme.r(10) : Theme.circle(height)
        color: b.danger ? M3.error : b.selected ? M3.primary
             : M3.a(b.tint, b.tonal ? 0.10 : 0)
        scale: ma.pressed ? 0.92 : 1
        Behavior on radius { NetSpring { token: "fast" } }
        Behavior on scale { NetSpring { token: "fast" } }
        Behavior on color { ColorAnimation { duration: Motion.ms(120) } }
        StateLayer { radius: parent.radius; tint: b.tint; hovered: ma.containsMouse; pressed: ma.pressed }

        Item {
            id: turner
            anchors.centerIn: parent
            width: 19; height: 19
            rotation: b.turn
            Behavior on rotation { NetSpring { token: "spatial" } }
            LineIcon {
                id: glyph
                name: b.icon
                size: 19
                color: b.danger ? M3.errorText : b.selected ? M3.primaryText : b.tint
                RotationAnimation on rotation {
                    running: b.spinning && Motion.ambient && b.visible
                    loops: Animation.Infinite
                    from: 0; to: 360
                    duration: Motion.loop(900)
                    onRunningChanged: if (!running) glyph.rotation = 0
                }
            }
        }
    }

    Timer { id: rest; interval: 650; running: ma.containsMouse && !ma.pressed && b.tip !== "" }
    property bool tipShown: false
    Connections { target: rest; function onTriggered() { b.tipShown = true } }

    Rectangle {
        visible: opacity > 0
        opacity: b.tipShown && ma.containsMouse ? 1 : 0
        Behavior on opacity { NetSpring { token: "fx" } }
        anchors.top: parent.bottom
        anchors.topMargin: 4
        anchors.horizontalCenter: parent.horizontalCenter
        width: label.implicitWidth + 14
        height: 24
        radius: Theme.r(8)
        color: M3.surfaceText
        z: 50
        Text {
            id: label
            anchors.centerIn: parent
            text: b.tip
            color: M3.surface
            font.family: Appearance.font
            font.pixelSize: M3.microSize
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        anchors.margins: -2
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: b.clicked()
        onContainsMouseChanged: if (!containsMouse) b.tipShown = false
        onPressed: b.tipShown = false
    }
}
