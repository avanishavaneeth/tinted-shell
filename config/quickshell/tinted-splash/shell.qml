// Startup splash in the Matugen colours. Run with `qs -p <this file>`; it quits by itself.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    property real mark: 0         // opacity of your logo
    property real tinted: 0         // opacity of the greeting
    property real leave: 1          // whole overlay, 1 -> 0 at the end
    readonly property var soft: [0.45, 0, 0.25, 1, 1, 1]

    // Matugen colours; black and white if the file is missing or broken
    property var colours: ({})
    FileView {
        path: Quickshell.env("HOME") + "/.config/quickshell/theme.wallpaper.json"
        blockLoading: true
        onLoaded: { try { root.colours = JSON.parse(text()) } catch (e) {} }
    }
    readonly property color bg: colours.bg || "#000000"
    readonly property color fg: colours.fg || "#ffffff"
    readonly property color accent: colours.notchColor || "#ffffff"
    readonly property string user: {
        const u = Quickshell.env("USER") || ""
        return u.charAt(0).toUpperCase() + u.slice(1)
    }

    Component.onCompleted: {
        sequence.start()
        // detached, so the last note can finish after the splash has quit
        Quickshell.execDetached(["bash", Quickshell.shellDir + "/../scripts/boot-sound.sh", "splash"])
    }
    Timer { interval: 6500; running: true; onTriggered: Qt.quit() }   // safety net

    component Fade: NumberAnimation {
        target: root
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.soft
    }

    SequentialAnimation {           // about 5.1 s, as long as the chime
        id: sequence
        onFinished: Qt.quit()
        PauseAnimation { duration: 150 }
        Fade { property: "mark"; to: 1; duration: 700 }
        PauseAnimation { duration: 600 }
        Fade { property: "mark"; to: 0; duration: 500 }
        Fade { property: "tinted"; to: 1; duration: 800 }
        PauseAnimation { duration: 1700 }
        Fade { property: "leave"; to: 0; duration: 600 }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            readonly property bool main: modelData === Quickshell.screens[0]
            readonly property real unit: Math.max(0.8, height / 1080)

            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "tinted-splash"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Rectangle {
                anchors.fill: parent
                color: root.bg
                opacity: root.leave

                Rectangle {         // a ring that ripples out from behind the logo
                    property real p: 0
                    anchors.centerIn: parent
                    visible: win.main
                    width: Math.round((144 + 150 * p) * win.unit); height: width; radius: width / 2
                    color: "transparent"
                    border { width: Math.max(1, 3 * win.unit * (1 - p)); color: root.accent }
                    opacity: p > 0 ? (1 - p) * root.mark : 0
                    SequentialAnimation on p {
                        PauseAnimation { duration: 550 }
                        NumberAnimation { from: 0; to: 1; duration: 900; easing.type: Easing.OutCubic }
                    }
                }

                Image {             // the logo picked in Settings: spins in, then settles
                    anchors.centerIn: parent
                    visible: win.main
                    width: Math.round(144 * win.unit); height: width
                    source: "file://" + Quickshell.env("HOME") + "/.config/quickshell/assets/icons/distro.svg"
                    sourceSize: Qt.size(width * 2, height * 2)
                    fillMode: Image.PreserveAspectFit
                    opacity: root.mark
                    scale: 0.55 + 0.45 * pop
                    property real pop: 0
                    NumberAnimation on pop { from: 0; to: 1; duration: 1100; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
                    NumberAnimation on rotation { from: -180; to: 0; duration: 1200; easing.type: Easing.OutCubic }
                }

                Column {            // greeting, after the logo
                    anchors.centerIn: parent
                    visible: win.main
                    opacity: root.tinted
                    spacing: Math.round(14 * win.unit)
                    transform: Translate { y: (1 - root.tinted) * 14 * win.unit }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Welcome, " + root.user
                        color: root.fg
                        font { family: "Inter"; weight: Font.Light; pixelSize: Math.round(42 * win.unit); letterSpacing: -0.5 }
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.round(44 * win.unit * root.tinted); height: Math.max(2, Math.round(3 * win.unit))
                        radius: height / 2
                        color: root.accent
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "TINTED"
                        color: root.accent
                        font { family: "Inter"; weight: Font.Medium; pixelSize: Math.round(12 * win.unit); letterSpacing: 6 * win.unit }
                    }
                }
            }
        }
    }
}
