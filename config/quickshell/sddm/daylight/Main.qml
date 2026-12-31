import QtQuick
import QtQuick.Effects
import SddmComponents 2.0

// Login screen laid out like the shell's lock screen (lock/Content.qml).
Rectangle {
    id: root
    width: Screen.width
    height: Screen.height
    color: pal.bg

    ThemePalette { id: pal }          // rewritten by scripts/wallpaper-sync.sh
    property real u: Math.max(0.72, Math.min(1.35, height / 900, width / 1440))
    property string fontName: config.fontFamily || "JetBrainsMono Nerd Font"
    property int session: Math.max(0, sessionModel.lastIndex)
    property bool busy: false
    property bool failed: false
    property date now: new Date()

    function submit() {
        if (busy || password.text.length === 0) return
        busy = true
        failed = false
        sddm.login(user.text, password.text, session)
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.busy = false
            root.failed = true
            password.text = ""
            password.forceActiveFocus()
        }
    }
    Timer { interval: 5000; running: true; repeat: true; onTriggered: root.now = new Date() }

    component Label: Text {
        color: pal.muted
        font.family: root.fontName
        font.pixelSize: 12 * root.u
        horizontalAlignment: Text.AlignHCenter
    }
    component Link: Label {
        signal clicked()
        MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: parent.clicked() }
    }

    Image {
        anchors.fill: parent
        source: config.wallpaper || "assets/wallpaper.jpg"
        fillMode: Image.PreserveAspectCrop
        layer.enabled: true
        layer.effect: MultiEffect { blurEnabled: true; blur: 0.82; blurMax: 28 }
    }
    Rectangle { anchors.fill: parent; color: Qt.alpha(pal.bg, 0.42) }

    Column {
        anchors.centerIn: parent
        width: Math.min(parent.width * 0.88, 440 * root.u)
        spacing: 18 * root.u

        Label {
            width: parent.width
            text: Qt.formatTime(root.now, config.timeFormat || "h:mm AP")
            color: pal.fg
            font.pixelSize: 76 * root.u
            font.weight: Font.Light
            font.letterSpacing: -1.5 * root.u
        }
        Label { width: parent.width; text: Qt.formatDate(root.now, "dddd, d MMMM"); font.pixelSize: 15 * root.u }
        Item { width: 1; height: 12 * root.u }
        TextInput {
            id: user
            width: parent.width
            horizontalAlignment: TextInput.AlignHCenter
            text: userModel.lastUser
            color: pal.fg
            font.family: root.fontName
            font.pixelSize: 27 * root.u
            font.weight: Font.Medium
            KeyNavigation.tab: password
            onAccepted: password.forceActiveFocus()
        }
        Label { width: parent.width; text: "Signed out"; font.pixelSize: 13 * root.u }

        Rectangle {
            width: parent.width
            height: 60 * root.u
            radius: 17 * root.u
            color: Qt.alpha(pal.glass, 0.74)
            border.width: 1
            border.color: Qt.alpha(pal.muted, 0.34)
            clip: true

            TextInput {
                id: password
                anchors.fill: parent
                anchors.leftMargin: 22 * root.u
                anchors.rightMargin: 22 * root.u
                verticalAlignment: TextInput.AlignVCenter
                horizontalAlignment: TextInput.AlignHCenter
                color: pal.fg
                font.family: root.fontName
                font.pixelSize: 17 * root.u
                echoMode: TextInput.Password
                passwordCharacter: "●"
                enabled: !root.busy
                focus: true
                KeyNavigation.tab: user
                onAccepted: root.submit()
                onTextEdited: root.failed = false
            }
            Label {
                anchors.centerIn: parent
                visible: password.text.length === 0
                text: root.busy ? "CHECKING PASSWORD" : "PASSWORD"
                font.pixelSize: 11 * root.u
                font.letterSpacing: 1.5 * root.u
            }
        }
        Label {
            width: parent.width
            text: root.failed ? "Wrong password. Please try again."
                              : (root.busy ? "Verifying password..." : "Press Enter to sign in")
            color: root.failed ? pal.errorColor : pal.muted
        }
        Rectangle {
            width: 150 * root.u
            height: 42 * root.u
            anchors.horizontalCenter: parent.horizontalCenter
            radius: 14 * root.u
            color: Qt.alpha(pal.ink, 0.92)
            Label {
                anchors.centerIn: parent
                text: root.busy ? "VERIFYING" : "SIGN IN"
                color: pal.bg
                font.pixelSize: 11 * root.u
                font.weight: Font.DemiBold
                font.letterSpacing: 1.2 * root.u
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.submit() }
        }
    }

    // Session picker: click to cycle (choose Hyprland here).
    Repeater {
        model: sessionModel
        delegate: Link {
            required property int index
            required property string name
            x: 24; y: root.height - height - 24
            visible: index === root.session
            text: "Session: " + name
            onClicked: root.session = (root.session + 1) % sessionModel.rowCount()
        }
    }
    Row {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 24
        spacing: 24
        Link { text: "Sleep"; visible: sddm.canSuspend; onClicked: sddm.suspend() }
        Link { text: "Restart"; visible: sddm.canReboot; onClicked: sddm.reboot() }
        Link { text: "Shut down"; visible: sddm.canPowerOff; onClicked: sddm.powerOff() }
    }
}
