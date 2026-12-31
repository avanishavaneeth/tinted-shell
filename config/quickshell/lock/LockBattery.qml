// The same drawn battery the bar uses: outline, real charge level, bolt while charging.
import QtQuick
import QtQuick.Shapes
import Quickshell.Services.UPower
import "../core"

Row {
    id: b
    property real u: 1
    readonly property var bat: UPower.displayDevice
    readonly property bool charging: bat && bat.state === UPowerDeviceState.Charging
    readonly property int pct: bat ? Math.round(bat.percentage * 100) : 0
    visible: !!bat && bat.isLaptopBattery
    spacing: 6 * u
    Item {
        anchors.verticalCenter: parent.verticalCenter
        width: 22 * b.u; height: 12 * b.u
        Rectangle {
            width: parent.width - 2 * b.u; height: parent.height
            radius: 3 * b.u; color: "transparent"
            border.width: 1.4 * b.u; border.color: Theme.cFg
            Rectangle {
                x: 2.5 * b.u; y: x
                height: parent.height - 2 * y
                width: (parent.width - 2 * x) * Math.max(0, Math.min(100, b.pct)) / 100
                radius: b.u; color: Theme.cFg
                opacity: b.charging ? 0.45 : 1
            }
            Shape {
                visible: b.charging
                anchors.centerIn: parent
                width: 8; height: 10; scale: b.u
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: Theme.cFg; strokeColor: "transparent"; strokeWidth: -1
                    PathSvg { path: "M5 0 L0 6 H3.5 L3 10 L8 4 H4.5 Z" }
                }
            }
        }
        Rectangle {
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            width: 1.5 * b.u; height: 5 * b.u; radius: width / 2; color: Theme.cFg
        }
    }
    LockIcon { u: b.u; anchors.verticalCenter: parent.verticalCenter; text: b.pct + "%"; font.pixelSize: 13 * b.u }
}
