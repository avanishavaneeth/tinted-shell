// MenuChip.qml - the shared rounded choice used by floating shell menus.
import QtQuick
import "../core"

G2Rect {
    id: chip
    property string label: ""
    property bool selected: false
    signal clicked()

    implicitWidth: Math.max(60, labelText.implicitWidth + 28)
    implicitHeight: 40
    height: implicitHeight
    radius: Theme.r(selected ? 14 : 20)
    color: selected ? Colors.wallAccent : Qt.alpha(Colors.fg, hit.containsMouse ? 0.14 : 0.07)
    scale: hit.pressed ? 0.95 : (hit.containsMouse ? 1.015 : 1)
    opacity: enabled ? 1 : 0.42

    Behavior on radius { NumberAnimation { duration: Motion.widget(220); easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: Motion.widget(180); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Motion.widget(240); easing.type: Easing.OutBack } }

    Text {
        id: labelText
        anchors.centerIn: parent
        width: Math.max(0, parent.width - 16)
        text: chip.label
        font.family: Appearance.font
        font.pixelSize: 13
        fontSizeMode: Text.Fit
        minimumPixelSize: 9
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.NoWrap
        font.weight: Font.Medium
        color: chip.selected ? Colors.bg : Colors.fg
    }

    MouseArea {
        id: hit
        anchors.fill: parent
        enabled: chip.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: chip.clicked()
    }
}
