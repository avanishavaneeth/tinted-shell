// Segmented.qml - one pill holding a row of choices (Off / 15m / ... / ∞).
import QtQuick
import "../core"

Rectangle {
    id: s
    property var options: []          // [{ label, value }]
    property var current
    signal picked(var value)

    height: 46
    radius: Theme.circle(height)
    color: Theme.alpha(M3.surfaceText, 0.06)

    Row {
        x: 4; y: 4
        Repeater {
            model: s.options
            delegate: Rectangle {
                id: seg
                required property var modelData
                readonly property bool on: s.current === modelData.value
                width: (s.width - 8) / s.options.length
                height: s.height - 8
                radius: Theme.circle(height)
                color: on ? M3.primary : area.containsMouse ? Theme.alpha(M3.surfaceText, 0.08) : "transparent"
                Behavior on color { ColorAnimation { duration: Motion.ms(160) } }
                Text {
                    anchors.centerIn: parent
                    text: seg.modelData.label
                    color: seg.on ? M3.primaryText : M3.surfaceText
                    font.family: M3.font; font.pixelSize: seg.modelData.label === "\u221e" ? 18 : 12; font.weight: Font.Medium
                }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: s.picked(seg.modelData.value) }
            }
        }
    }
}
