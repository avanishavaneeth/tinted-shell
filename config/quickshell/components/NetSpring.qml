// A number animation with a Material 3 spring feel; obeys the shell's speed setting.
import QtQuick
import "../core"
import "../core/Springs.js" as Springs

NumberAnimation {
    property string token: "spatial"
    duration: Motion.panel(Springs.ms(token))
    easing.type: Easing.BezierSpline
    easing.bezierCurve: Springs.curve(token)
}
