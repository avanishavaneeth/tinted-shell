import QtQuick
import "../core"

Item {
    id: btn
    property real u: 1
    property int code
    property string kind: "cookie6"
    property bool hot: false
    property bool filled: false
    signal tapped()
    width: 38 * u; height: width
    scale: area.pressed ? 0.88 : area.containsMouse ? 1.1 : 1
    Behavior on scale { NumberAnimation { duration: Motion.ms(320); easing.type: Easing.OutBack } }
    MShape {
        anchors.fill: parent
        kind: btn.kind
        color: btn.hot ? Theme.cDanger : btn.filled ? Theme.cOnWallAccent : Theme.alpha(Theme.cFg, area.containsMouse ? 0.18 : 0.08)
        rotation: area.containsMouse ? 45 : 0
        Behavior on rotation { NumberAnimation { duration: Motion.ms(500); easing.type: Easing.OutCubic } }
    }
    LockIcon { u: btn.u; anchors.centerIn: parent; text: String.fromCodePoint(btn.code); color: btn.hot || btn.filled ? Theme.cBg : Theme.cFg }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.tapped() }
}
