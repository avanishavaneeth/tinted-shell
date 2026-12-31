import QtQuick
import "../core"

Rectangle {
    property real u: 1
    height: 52 * u; radius: height / 2; color: Theme.alpha(Theme.cSurface2, 0.95)
}
