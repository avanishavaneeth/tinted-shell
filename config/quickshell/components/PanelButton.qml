// PanelButton.qml - pill control for network panel (label and/or icon).
import QtQuick
import "../core"
import "../components"

G2Rect {
    id: btn
    property string label: ""
    property string iconName: ""   // LineIcon asset name under assets/icons/
    property bool primary: false
    signal clicked()

    readonly property bool hasIcon: iconName !== ""
    readonly property bool hasLabel: label !== ""

    implicitWidth: hasLabel
        ? (btnText.implicitWidth + (hasIcon ? 40 : 32))
        : 34
    implicitHeight: 34
    radius: height / 2

    color: primary
        ? Qt.tint(Colors.wallAccent, Qt.alpha(Colors.bg, btnArea.pressed ? 0.2 : btnArea.containsMouse ? 0.1 : 0))
        : Qt.alpha(Colors.fg, btnArea.pressed ? 0.20 : btnArea.containsMouse ? 0.14 : 0.08)
    Behavior on color { ColorAnimation { duration: Motion.ms(120) } }

    Row {
        anchors.centerIn: parent
        spacing: 6
        LineIcon {
            visible: btn.hasIcon
            anchors.verticalCenter: parent.verticalCenter
            name: btn.iconName
            size: 16
            color: btn.primary ? Colors.bg : Colors.fg
        }
        Text {
            id: btnText
            visible: btn.hasLabel
            anchors.verticalCenter: parent.verticalCenter
            text: btn.label
            color: btn.primary ? Colors.bg : Colors.fg
            font.family: Appearance.font
            font.pixelSize: 13
            font.bold: btn.primary
        }
    }

    MouseArea {
        id: btnArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.clicked()
    }
}
