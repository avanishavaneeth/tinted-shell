// One network or device. Click connects; a connected or saved row has a cog that opens a
// drawer (auto-connect, forget); a locked network opens a password drawer.
import QtQuick
import "../core"
import "../components"

Item {
    id: row

    required property int index
    required property string key
    required property string name
    required property string label
    required property string kind
    required property string icon
    required property int level
    required property string band
    required property bool secure
    required property bool enterprise
    required property bool wep
    required property bool known
    required property bool connected
    required property bool autoconnect
    required property int battery
    required property var panel              // ConnectionPanel's root

    readonly property bool busy: panel.busyKey === key
    readonly property bool failed: panel.errorKey === key
    readonly property bool open: panel.expandedKey === key
    readonly property bool asking: open && panel.askPassword
    readonly property bool first: ListView.view ? index === 0 : false
    readonly property bool last: ListView.view ? index === ListView.view.count - 1 : false
    readonly property color ink: connected ? M3.primaryContainerText : M3.surfaceText
    property real headH: connected ? 72 : 58
    Behavior on headH { NetSpring { token: "fast" } }
    property bool showPassword: false        // stays put while the drawer is closing
    onOpenChanged: if (open) showPassword = panel.askPassword
    onAskingChanged: if (open) showPassword = asking
    Component.onCompleted: showPassword = asking

    width: ListView.view ? ListView.view.width : 0
    height: headH + drawer.height

    function deviceIcon() {
        const i = icon
        if (i.indexOf("head") >= 0) return "dev-headphones"
        if (i.indexOf("audio") >= 0) return "dev-speaker"
        if (i.indexOf("mouse") >= 0 || i.indexOf("tablet") >= 0) return "dev-mouse"
        if (i.indexOf("keyboard") >= 0) return "dev-keyboard"
        if (i.indexOf("phone") >= 0) return "dev-phone"
        if (i.indexOf("gaming") >= 0) return "dev-gamepad"
        if (i.indexOf("computer") >= 0) return "dev-computer"
        if (i.indexOf("watch") >= 0 || i.indexOf("wearable") >= 0) return "dev-watch"
        return "bluetooth"
    }

    // grouped-list shape: big corners outside the group, small ones between rows
    Rectangle {
        id: bg
        anchors.fill: parent
        readonly property real big: Theme.r(22)
        readonly property real small: Theme.r(6)
        readonly property real rTop: row.first || row.connected || hit.pressed ? big : small
        readonly property real rBottom: row.last || row.connected || hit.pressed ? big : small
        topLeftRadius: rTop; topRightRadius: rTop
        bottomLeftRadius: rBottom; bottomRightRadius: rBottom
        color: row.connected ? M3.primaryContainer : M3.surfaceContainer
        Behavior on color { ColorAnimation { duration: Motion.ms(160) } }
        border.width: row.ListView.isCurrentItem && row.panel.keyboardNav ? 2 : 0
        border.color: M3.primary
        clip: true

        Rectangle {
            anchors.fill: parent
            topLeftRadius: bg.rTop; topRightRadius: bg.rTop
            bottomLeftRadius: bg.rBottom; bottomRightRadius: bg.rBottom
            color: row.ink
            opacity: hit.pressed ? 0.12 : hit.containsMouse ? 0.06 : 0
            Behavior on opacity { NetSpring { token: "fastFx" } }
        }
    }

    Item {
        id: head
        width: parent.width
        height: row.headH

        MouseArea {
            id: hit
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: row.panel.tap(row)
        }

        Rectangle {
            id: badge
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            width: row.connected ? 46 : 38
            height: width
            radius: row.connected ? Theme.r(16) : Theme.circle(height)
            color: row.connected ? M3.primary : M3.a(M3.surfaceText, 0.07)
            scale: hit.pressed ? 0.92 : 1
            Behavior on width { NetSpring { token: "fast" } }
            Behavior on radius { NetSpring { token: "fast" } }
            Behavior on scale { NetSpring { token: "fast" } }

            NetSignal {
                visible: row.kind === "wifi"
                anchors.centerIn: parent
                level: row.level
                color: row.connected ? M3.primaryText : M3.surfaceText
            }
            LineIcon {
                visible: row.kind !== "wifi"
                anchors.centerIn: parent
                name: row.deviceIcon()
                size: 21
                color: row.connected ? M3.primaryText : M3.surfaceText
            }
            Rectangle {
                visible: row.kind === "wifi" && row.secure
                anchors { right: parent.right; bottom: parent.bottom; margins: -2 }
                width: 16; height: 16; radius: 8
                color: M3.surfaceContainerHigh
                LineIcon { anchors.centerIn: parent; name: "net-lock"; size: 10; color: M3.surfaceText }
            }
        }

        Column {
            anchors {
                left: badge.right; leftMargin: 12
                right: actions.left; rightMargin: 8
                verticalCenter: parent.verticalCenter
            }
            spacing: 3

            Text {
                width: parent.width
                text: row.panel.revealNames ? row.name : row.label
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: row.ink
                font.family: Appearance.font
                font.pixelSize: M3.bodySize
                font.weight: row.connected ? Font.DemiBold : Font.Medium
            }

            Row {
                spacing: 6
                visible: row.connected || row.known || row.busy || row.failed || row.battery >= 0 || row.band !== ""
                LineIcon {
                    visible: row.connected && !row.busy && !row.failed
                    name: "net-check"; size: 12; color: M3.primary
                }
                LineIcon {
                    visible: row.known && !row.connected && !row.busy && !row.failed
                    name: "net-saved"; size: 12; color: M3.surfaceVariantText
                }
                Text {
                    visible: row.band !== "" && !row.busy && !row.failed
                    text: row.band
                    color: M3.a(row.ink, 0.75)
                    font.family: Appearance.font
                    font.pixelSize: M3.microSize
                }
                LineIcon {
                    visible: row.battery >= 0 && !row.busy && !row.failed
                    name: "net-battery"; size: 13; color: M3.a(row.ink, 0.75)
                }
                Text {
                    visible: row.battery >= 0 && !row.busy && !row.failed
                    text: row.battery + "%"
                    color: M3.a(row.ink, 0.75)
                    font.family: Appearance.font
                    font.pixelSize: M3.microSize
                }
                Text {
                    visible: row.busy || row.failed
                    text: row.failed ? row.panel.errorLabel(row.panel.errorCode) : row.panel.busyLabel()
                    color: row.failed ? M3.error : M3.primary
                    font.family: Appearance.font
                    font.pixelSize: M3.microSize
                    font.weight: Font.Medium
                }
            }
        }

        Row {
            id: actions
            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
            spacing: 2

            NetIconButton {
                visible: row.busy
                icon: "net-refresh"
                spinning: true
                tint: M3.primary
            }
            NetIconButton {
                visible: row.connected && !row.busy
                icon: "net-unlink"
                tip: "Disconnect"
                tonal: true
                tint: row.ink
                onClicked: row.panel.act("disconnect", row.key)
            }
            NetIconButton {
                visible: (row.known || row.connected) && !row.busy
                icon: "net-cog"
                selected: row.open && !row.asking
                turn: row.open && !row.asking ? 90 : 0
                tint: row.ink
                onClicked: row.panel.toggleDrawer(row.key)
            }
        }
    }

    Item {
        id: drawer
        y: row.headH
        width: parent.width
        height: row.open ? (row.showPassword ? 54 : 52) : 0
        Behavior on height { NetSpring { token: "fast" } }
        clip: true
        visible: height > 0.5
        opacity: row.open ? 1 : 0
        Behavior on opacity { NetSpring { token: "fx" } }

        Loader {
            width: parent.width
            active: drawer.visible || row.open
            sourceComponent: row.showPassword ? passwordBox : optionsBox
        }
    }

    Component {
        id: passwordBox
        Item {
            height: 54
            readonly property bool ready: field.text.length >= (row.wep ? 5 : 8)
            function submit() {
                if (!ready || row.panel.busyKey !== "") return
                const secret = field.text
                field.text = ""
                row.panel.act("connect", row.key, secret)
            }
            Rectangle {
                x: 10
                width: parent.width - 20
                height: 44
                radius: Theme.r(14)
                color: M3.surface
                border.width: field.activeFocus ? 2 : 1
                border.color: row.failed ? M3.error : field.activeFocus ? M3.primary : M3.outlineVariant

                LineIcon { id: lock; x: 12; anchors.verticalCenter: parent.verticalCenter
                    name: "net-lock"; size: 15; color: M3.surfaceVariantText }
                // No "show password" button on purpose: this panel is used on stream.
                TextInput {
                    id: field
                    anchors { left: lock.right; leftMargin: 10; right: go.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    echoMode: TextInput.Password
                    passwordMaskDelay: 0
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                    maximumLength: 64
                    clip: true
                    color: M3.surfaceText
                    selectionColor: M3.primary
                    font.family: Appearance.font
                    font.pixelSize: M3.bodySize
                    onAccepted: submit()
                    Keys.onEscapePressed: row.panel.collapse()
                    Component.onCompleted: forceActiveFocus()
                    Text {
                        visible: field.text.length === 0
                        text: "Password"
                        color: M3.surfaceVariantText
                        font: field.font
                    }
                }
                NetIconButton {
                    id: go
                    anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                    size: 36
                    icon: "net-arrow"
                    selected: ready
                    opacity: ready ? 1 : 0.4
                    onClicked: submit()
                }
            }
        }
    }

    Component {
        id: optionsBox
        Item {
            height: 52
            Row {
                anchors { right: parent.right; rightMargin: 10; top: parent.top; topMargin: 4 }
                spacing: 8

                NetPill {
                    icon: "net-bolt"
                    label: "Auto"
                    fillColor: row.autoconnect ? M3.primary : M3.a(M3.surfaceText, 0.08)
                    textColor: row.autoconnect ? M3.primaryText : M3.surfaceText
                    onClicked: row.panel.act("autoconnect", row.key, "", !row.autoconnect)
                }
                NetPill {
                    readonly property bool sure: row.panel.confirmKey === row.key
                    icon: "net-trash"
                    label: sure ? "Forget?" : "Forget"
                    fillColor: sure ? M3.error : M3.a(M3.surfaceText, 0.08)
                    textColor: sure ? M3.errorText : M3.surfaceText
                    onClicked: {
                        if (sure) row.panel.act("forget", row.key)
                        else row.panel.confirmKey = row.key
                    }
                }
            }
        }
    }
}
