import QtQuick
import QtQuick.Effects

Rectangle {
    id: root
    width: 1920; height: 1080
    color: config.bg
    readonly property real u: Math.max(0.72, Math.min(1.35, height / 900, width / 1440))
    property int session: Math.max(0, sessionModel.lastIndex)
    property date now: new Date()
    property bool failed: false
    property real grow: 0
    Behavior on grow { NumberAnimation { duration: 900; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.3, 0, 0, 1, 1, 1] } }
    property string windowShape: "cookie9"
    function shuffle() {        // any shape but the current one
        const all = ["oval", "cookie4", "cookie6", "cookie9", "cookie12", "clover", "sunny", "square", "pentagon", "circle"]
        const rest = all.filter(k => k !== windowShape)
        windowShape = rest[Math.floor(Math.random() * rest.length)]
    }
    Timer { interval: 3000; repeat: true; running: true; onTriggered: root.shuffle() }
    property string user: userModel.lastUser      // who is logging in
    property bool picking: false                  // user list open
    function choose(name) { user = name; picking = false; failed = false; password.text = ""; password.forceActiveFocus() }
    function login() { sddm.login(user, password.text, session) }
    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.now = new Date() }
    Connections {
        target: sddm
        function onLoginSucceeded() { root.grow = 1 }
        function onLoginFailed() { root.failed = true; password.text = "" }
    }

    Image { id: picture; anchors.fill: parent; source: config.wallpaper; fillMode: Image.PreserveAspectCrop; visible: false }
    Item {
        id: shape
        anchors.fill: parent; visible: false; layer.enabled: true
        MShape {
            anchors.centerIn: parent; width: 350 * root.u; height: width; kind: root.windowShape
            soften: root.grow
            scale: 1 + root.grow * (Math.hypot(root.width, root.height) / width * 1.1)
            rotation: password.length * 20
            Behavior on rotation { NumberAnimation { duration: 500; easing.type: Easing.OutBack } }
        }
    }
    MultiEffect { anchors.fill: parent; source: picture; maskEnabled: true; maskSource: shape; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }

    Item {
        anchors.fill: parent
        opacity: Math.max(0, 1 - root.grow * 2.5)
        Column {
            anchors.centerIn: parent; spacing: -28 * root.u
            Repeater {
                model: [Qt.formatTime(root.now, "HH"), Qt.formatTime(root.now, "mm")]
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData; color: index ? config.accent : config.fg
                    style: Text.Raised; styleColor: "#66000000"
                    font.family: "Inter"; font.pixelSize: 128 * root.u; font.weight: Font.Black
                }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter; y: parent.height / 2 + 192 * root.u
            text: root.failed ? "Wrong password" : ""
            color: config.fg; font.family: config.fontFamily; font.pixelSize: 15 * root.u
        }
        Rectangle {             // profile: the kind of session you log in to
            anchors { right: field.left; rightMargin: 10 * root.u; verticalCenter: field.verticalCenter }
            width: profile.width + 24 * root.u; height: field.height; radius: height / 2; color: config.surface
            Row {
                id: profile
                anchors.centerIn: parent; spacing: 8 * root.u
                IconButton {
                    ink: config.fg; tip: config.surface; name: "Switch profile"
                    path: "M3 5h18v11H3z M9 20h6 M12 16v4"
                    onTapped: root.session = (root.session + 1) % sessionModel.rowCount()
                }
                Repeater {
                    model: sessionModel
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: index === root.session; text: model.name; color: config.fg
                        font.family: config.fontFamily; font.pixelSize: 14 * root.u; rightPadding: 6
                    }
                }
            }
        }
        MouseArea { anchors.fill: parent; enabled: root.picking; onClicked: root.picking = false }
        Rectangle {             // user: top left, same pill as the others
            id: userPill
            x: 36 * root.u; y: 36 * root.u
            width: userRow.width + 24 * root.u; height: 54 * root.u; radius: height / 2; color: config.surface
            Row {
                id: userRow
                anchors.centerIn: parent; spacing: 8 * root.u
                IconButton {
                    ink: config.fg; tip: config.surface; name: "Switch user"; below: true
                    path: "M12 12a4 4 0 1 0 0-8a4 4 0 0 0 0 8z M4 20c1-4 4-6 8-6s7 2 8 6"
                    onTapped: root.picking = !root.picking
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.user || "Choose user"; color: config.fg; rightPadding: 6
                    font.family: config.fontFamily; font.pixelSize: 14 * root.u
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.picking = !root.picking }
                }
            }
        }
        Rectangle {             // the other accounts
            anchors { left: userPill.left; top: userPill.bottom; topMargin: 8 * root.u }
            width: Math.max(userPill.width, 200 * root.u); height: users.height + 16 * root.u
            radius: 27 * root.u; color: config.surface
            visible: opacity > 0; opacity: root.picking ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
            Column {
                id: users
                x: 8 * root.u; y: 8 * root.u; width: parent.width - 16 * root.u; spacing: 2
                Repeater {
                    model: userModel
                    Rectangle {
                        required property string name
                        width: users.width; height: 40 * root.u; radius: height / 2
                        color: over.containsMouse || name === root.user ? "#26808080" : "transparent"
                        Text {
                            x: 16 * root.u; anchors.verticalCenter: parent.verticalCenter
                            text: parent.name; color: config.fg
                            font.family: config.fontFamily; font.pixelSize: 14 * root.u
                            font.weight: parent.name === root.user ? Font.DemiBold : Font.Normal
                        }
                        MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.choose(parent.name) }
                    }
                }
            }
        }
        Rectangle {             // power
            anchors { left: field.right; leftMargin: 10 * root.u; verticalCenter: field.verticalCenter }
            width: powerRow.width + 20 * root.u; height: field.height; radius: height / 2; color: config.surface
            Row {
                id: powerRow
                anchors.centerIn: parent; spacing: 4 * root.u
                IconButton { ink: config.fg; tip: config.surface; name: "Sleep"; path: "M20 14A8.5 8.5 0 1 1 10 4A7 7 0 0 0 20 14z"; onTapped: sddm.suspend() }
                IconButton { ink: config.fg; tip: config.surface; name: "Restart"; path: "M19 12a7 7 0 1 1-2-5 M17 3v4h-4"; onTapped: sddm.reboot() }
                IconButton { ink: config.fg; tip: config.surface; name: "Shut down"; path: "M12 3v8 M7 6.500a8 8 0 1 0 10 0"; onTapped: sddm.powerOff() }
            }
        }
        Rectangle {
            id: field
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 36 * root.u }
            width: 300 * root.u; height: 54 * root.u; radius: height / 2; color: config.surface
            TextInput {
                id: password
                anchors.fill: parent; opacity: 0; focus: true
                echoMode: TextInput.Password
                onAccepted: root.login()
                onTextEdited: { root.failed = false; root.shuffle() }
            }
            Text {
                x: 22 * root.u; anchors.verticalCenter: parent.verticalCenter
                visible: password.length === 0; text: "Password"; color: config.fg; opacity: 0.6; font.family: config.fontFamily; font.pixelSize: 14 * root.u
            }
            Row {
                x: 20 * root.u; anchors.verticalCenter: parent.verticalCenter; spacing: 4 * root.u
                Repeater {
                    model: Math.min(password.length, 10)
                    MShape {
                        width: 17 * root.u; height: width; color: config.fg
                        kind: ["cookie4", "triangle", "square", "clover", "pentagon", "sunny", "circle"][index % 7]
                        scale: 0
                        Component.onCompleted: scale = 1
                        Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
                    }
                }
            }
            MShape {
                anchors { right: parent.right; rightMargin: 8 * root.u; verticalCenter: parent.verticalCenter }
                width: 40 * root.u; height: width; kind: "cookie9"; color: config.button || config.accent
                Text { anchors.centerIn: parent; text: "→"; color: config.buttonText || config.surface; font.pixelSize: 18 * root.u }
                MouseArea { id: go; anchors.fill: parent; hoverEnabled: true; onClicked: root.login() }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter; y: -height - 14
                    width: 62; height: 28; radius: 14; color: config.surface; visible: go.containsMouse
                    Text { anchors.centerIn: parent; text: "Log in"; color: config.fg; font.pixelSize: 13 }
                }
            }
        }
    }
    Component.onCompleted: { shuffle(); password.forceActiveFocus() }
}
