// Tinted lock screen: a shaped window onto the wallpaper with the clock over it.
// On a correct password the window grows to fill the screen while everything else fades.
import QtQuick
import QtQuick.Effects
import Quickshell
import "../core"

Item {
    id: root

    property real u: Math.max(0.72, Math.min(1.35, height / 900, width / 1440))
    property string userName: ""
    property string wallpaper: ""
    property bool busy: false
    property bool failed: false
    property bool unlocking: false
    property real grow: unlocking ? 1 : 0
    Behavior on grow { NumberAnimation { duration: Motion.ms(900); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.3, 0, 0, 1, 1, 1] } }
    property string armed: ""           // power button waiting for a second click
    signal submitted(string password)
    property string windowShape: "cookie9"
    function shuffle() {        // any shape but the current one
        const all = ["oval", "cookie4", "cookie6", "cookie9", "cookie12", "clover", "sunny", "square", "pentagon", "circle"]
        const rest = all.filter(k => k !== windowShape)
        windowShape = rest[Math.floor(Math.random() * rest.length)]
    }
    Timer { interval: 3000; repeat: true; running: !root.unlocking; onTriggered: root.shuffle() }
    Component.onCompleted: shuffle()

    function focusInput() { passwordInput.forceActiveFocus() }
    function clear() { passwordInput.text = ""; shuffle() }
    function showFailure() { failed = true; clear() }
    function submit() { if (passwordInput.text.length > 0 && !busy && !unlocking) submitted(passwordInput.text) }
    function power(action) {
        if (action !== "suspend" && armed !== action) { armed = action; disarm.restart(); return }
        armed = ""
        Quickshell.execDetached(["systemctl", action])
    }
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = "" }
    Timer { id: tick; property date now: new Date(); interval: 1000; repeat: true; running: true; triggeredOnStart: true; onTriggered: now = new Date() }

    // ── the shaped window ──
    Image {
        id: picture
        anchors.fill: parent
        source: root.wallpaper
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
    }
    Item {
        id: shape
        anchors.fill: parent
        layer.enabled: true
        visible: false
        MShape {
            anchors.centerIn: parent
            width: 350 * root.u; height: width
            kind: root.windowShape
            soften: root.grow
            scale: 1 + root.grow * (Math.hypot(root.width, root.height) / width * 1.1)
            // turns a little with every keystroke
            property real turn: passwordInput.length * 20
            Behavior on turn { NumberAnimation { duration: Motion.ms(500); easing.type: Easing.OutBack } }
            rotation: turn + root.grow * 90
        }
    }
    MultiEffect {
        anchors.fill: parent
        source: picture
        maskEnabled: true
        maskSource: shape
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
    }

    Item {
        anchors.fill: parent
        opacity: Math.max(0, 1 - root.grow * 2.5)

        Column {
            anchors.centerIn: parent
            spacing: -28 * root.u
            scale: 1 + root.grow * 0.4
            Repeater {
                model: [Preferences.hours(tick.now), Preferences.minutes(tick.now)]
                Text {
                    required property string modelData
                    required property int index
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData
                    color: index === 0 ? Theme.cFg : Qt.tint(Theme.cFg, Theme.alpha(Theme.cOnWallAccent, 0.55))
                    style: Text.Raised; styleColor: "#66000000"
                    font.family: "Inter"; font.pixelSize: 128 * root.u; font.weight: Font.Black
                    font.letterSpacing: -5 * root.u; font.features: ({ "tnum": 1 })
                }
            }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height / 2 + 192 * root.u
            spacing: 6
            LockIcon { u: root.u; text: String.fromCodePoint(0xF033E); font.pixelSize: 14 * root.u }
            LockIcon { u: root.u; text: root.failed ? "Wrong password" : root.busy ? "Checking..." : "Locked"; font.pixelSize: 13 * root.u }
        }

        // ── bottom pills ──
        Row {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 36 * root.u }
            spacing: 10 * root.u

            LockPill { u: root.u;
                width: who.width + 28 * root.u
                Row {
                    id: who
                    anchors.centerIn: parent; spacing: 10 * root.u
                    MShape {
                        width: 36 * root.u; height: width; kind: "cookie12"; color: Theme.cOnWallAccent
                        LockIcon { u: root.u; anchors.centerIn: parent; text: root.userName.charAt(0).toUpperCase(); color: Theme.cBg }
                    }
                    LockIcon { u: root.u; anchors.verticalCenter: parent.verticalCenter; text: root.userName; font.pixelSize: 14 * root.u }
                }
            }

            LockPill { u: root.u;
                width: 280 * root.u
                border.width: root.failed ? 2 : 0; border.color: Theme.cDanger

                TextInput {             // invisible: it only takes the keystrokes
                    id: passwordInput
                    anchors.fill: parent
                    opacity: 0
                    echoMode: TextInput.Password
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                    enabled: !root.busy && !root.unlocking
                    focus: true
                    onAccepted: root.submit()
                    onTextEdited: { root.failed = false; root.shuffle() }
                }
                LockIcon { u: root.u;
                    x: 20 * root.u; anchors.verticalCenter: parent.verticalCenter
                    visible: passwordInput.length === 0
                    text: "Password"; color: Theme.cLabel2; font.pixelSize: 14 * root.u
                }
                Row {                   // one Material shape per character
                    x: 20 * root.u; anchors.verticalCenter: parent.verticalCenter
                    spacing: 4 * root.u
                    Repeater {
                        model: Math.min(passwordInput.length, 10)
                        MShape {
                            required property int index
                            width: 17 * root.u; height: width
                            kind: ["cookie4", "triangle", "square", "clover", "pentagon", "sunny", "circle"][index % 7]
                            color: Theme.cFg
                            scale: 0; rotation: -90
                            Component.onCompleted: { scale = 1; rotation = 0 }
                            Behavior on scale { NumberAnimation { duration: Motion.ms(300); easing.type: Easing.OutBack } }
                            Behavior on rotation { NumberAnimation { duration: Motion.ms(400); easing.type: Easing.OutCubic } }
                        }
                    }
                }
                LockButton { u: root.u;
                    anchors { right: parent.right; rightMargin: 8 * root.u; verticalCenter: parent.verticalCenter }
                    code: 0xF0054
                    kind: "cookie9"; filled: true
                    onTapped: root.submit()
                }
            }

            LockPill { u: root.u;
                width: tools.width + 24 * root.u
                Row {
                    id: tools
                    anchors.centerIn: parent; spacing: 4 * root.u
                    LockBattery { u: root.u; anchors.verticalCenter: parent.verticalCenter }
                    Item { width: 8 * root.u; height: 1 }
                    LockButton { u: root.u; code: 0xF0594; kind: "circle"; onTapped: root.power("suspend") }
                    LockButton { u: root.u; code: 0xF0425; kind: "circle"; hot: root.armed === "poweroff"; onTapped: root.power("poweroff") }
                    LockButton { u: root.u; code: 0xF0709; kind: "circle"; hot: root.armed === "reboot"; onTapped: root.power("reboot") }
                }
            }
        }
    }
}
