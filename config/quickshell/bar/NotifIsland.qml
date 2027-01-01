// Dynamic Island style notification: the clock pill stretches into a black island,
// shows the message (scrolling if long), then shrinks back into the clock.
import QtQuick
import QtQuick.Effects
import "../components"
import "../core"

Item {
    id: isle

    property real pillWidth: 120          // size of the clock pill it grows out of
    property real pillHeight: 30
    property bool atBottom: false
    property real maxWidth: 360
    property string edge: "top"
    property bool shadow: false
    readonly property real fullHeight: 36
    readonly property real lead: 38       // icon plus its spacing
    readonly property real openWidth: Math.max(pillWidth, Math.min(maxWidth, lead + line.implicitWidth + 18))

    property color fill: M3.surfaceContainer   // same surface as the bar pill
    readonly property color backing: M3.onGlass ? fill : M3.a(fill, Math.max(fill.a, 0.82))
    property real t: 0                    // 0 = pill, 1 = open island
    property real shakeX: 0

    visible: Preferences.alerting
    width: visible ? pillWidth + (openWidth - pillWidth) * t : 0
    height: visible ? pillHeight + (fullHeight - pillHeight) * t : 0
    anchors.horizontalCenterOffset: shakeX

    // identical recipe to the bar's Pill: floating capsule, or docked into the edge
    G2Rect {
        glass: true
        smoothing: 1
        anchors.fill: parent
        visible: Motion.dock < 1
        opacity: 1 - Motion.dock
        radius: Theme.circle(height)
        glassFill: M3.onGlass ? BarSettings.panelAlpha : 0.95
        glassFrost: M3.onGlass ? 5 : 11
        color: isle.backing
        layer.enabled: isle.shadow && visible
        layer.effect: MultiEffect {
            shadowEnabled: true; shadowColor: "#000000"
            shadowOpacity: Surface.shadowOpacity; shadowBlur: BarSettings.shadowSize
            shadowVerticalOffset: BarSettings.shadowLength; autoPaddingEnabled: true
        }
    }
    DockShape {
        visible: Motion.dock > 0
        opacity: Motion.dock
        edge: isle.edge
        x: -shoulder
        y: isle.edge === "top" ? -7 : 0
        bodyWidth: isle.width
        bodyHeight: isle.height + 7
        g2: true; g2Smoothing: 0.82
        shoulder: 10
        radius: Theme.r(15)
        glassFill: M3.onGlass ? BarSettings.panelAlpha : 0.95
        glassFrost: M3.onGlass ? 5 : 11
        color: isle.backing
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        // one click opens the card; two go straight to where it came from
        onClicked: single.restart()
        onDoubleClicked: { single.stop(); Preferences.alertOpenApp() }
    }
    Timer { id: single; interval: Qt.styleHints.mouseDoubleClickInterval; onTriggered: Preferences.alertExpand() }

    Item {
        id: content
        anchors.fill: parent
        clip: true
        opacity: 0

        Item {
            x: 10; width: 20; height: 20
            anchors.verticalCenter: parent.verticalCenter
            Image {
                id: icon
                anchors.fill: parent
                source: Preferences.alertIcon
                sourceSize: Qt.size(40, 40)
                fillMode: Image.PreserveAspectFit
            }
            LineIcon {
                anchors.centerIn: parent
                visible: icon.status !== Image.Ready
                name: Preferences.alertApp === "Battery" ? "mdi/battery-alert" : "mdi/bell"
                size: 16
                color: Preferences.alertUrgent ? Theme.cDanger : M3.ink
            }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -8
                cursorShape: Qt.PointingHandCursor
                onClicked: single.restart()
                onDoubleClicked: { single.stop(); Preferences.alertOpenApp() }
            }
        }

        Item {
            id: view
            x: isle.lead
            width: isle.openWidth - isle.lead - 16
            height: line.implicitHeight
            anchors.verticalCenter: parent.verticalCenter
            clip: true
            Row {
                id: line
                spacing: 8
                Text {
                    id: head
                    text: Preferences.alertTitle || Preferences.alertApp
                    textFormat: Text.PlainText
                    color: M3.ink
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12; font.bold: true
                }
                Text {
                    text: Preferences.alertBody
                    textFormat: Text.PlainText
                    color: M3.ink
                    font.family: head.font.family
                    font.pixelSize: 12
                    // reduced motion: no scrolling, just cut off with an ellipsis
                    width: Preferences.reducedMotion ? Math.min(implicitWidth, Math.max(0, view.width - head.implicitWidth - 8)) : implicitWidth
                    elide: Preferences.reducedMotion ? Text.ElideRight : Text.ElideNone
                }
            }
        }
    }

    readonly property real overflow: Math.max(0, line.implicitWidth - (openWidth - lead - 16))

    readonly property int scrollBy: Math.min(overflow, 170)

    SequentialAnimation {
        id: show
        PropertyAction { target: line; property: "x"; value: 0 }
        ParallelAnimation {
            NumberAnimation { target: isle; property: "t"; to: 1; duration: Preferences.reducedMotion ? 0 : 450
                easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spring }
            SequentialAnimation {
                PauseAnimation { duration: Preferences.reducedMotion ? 0 : 140 }
                NumberAnimation { target: content; property: "opacity"; to: 1; duration: 220 }
            }
        }
        ScriptAction { script: if (Preferences.alertUrgent && !Preferences.reducedMotion) shake.restart() }
        // Always back to the clock after about 5 s. A long message scrolls only as far
        // as it can in that time; the rest is read in the notification drawer.
        PauseAnimation { duration: 800 }
        NumberAnimation {
            target: line; property: "x"
            to: Preferences.reducedMotion ? 0 : -isle.scrollBy
            duration: isle.scrollBy * 16          // about 60 px a second
        }
        PauseAnimation { duration: 3250 - isle.scrollBy * 16 }
        NumberAnimation { target: content; property: "opacity"; to: 0; duration: 180 }
        NumberAnimation { target: isle; property: "t"; to: 0; duration: Preferences.reducedMotion ? 0 : 320
            easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
        ScriptAction { script: {
            if (isle.overflow > isle.scrollBy) Preferences.alertCutOff()
            Preferences.endAlert()
        } }
    }

    SequentialAnimation {
        id: shake
        loops: 2
        NumberAnimation { target: isle; property: "shakeX"; to: 3; duration: 60 }
        NumberAnimation { target: isle; property: "shakeX"; to: -3; duration: 110 }
        NumberAnimation { target: isle; property: "shakeX"; to: 0; duration: 60 }
    }

    function stopAll() { show.stop(); shake.stop(); shakeX = 0 }
    // callLater: let the new text get its width first
    function play() { stopAll(); Qt.callLater(show.restart) }

    Component.onCompleted: if (Preferences.alerting) play()
    Connections {
        target: Preferences
        function onAlertSeqChanged() { isle.play() }
        function onAlertingChanged() {
            if (!Preferences.alerting) { isle.stopAll(); isle.t = 0; content.opacity = 0 }
        }
    }
}
