// NetworkCore.qml - ilyamiro / Serpantinum-style network core for this shell.
// Big filled disc: Connected → primary gradient + SSID + status; Hold → disconnect.
import QtQuick
import QtQuick.Layouts
import "../core"

Item {
    id: root

    property string mode: "wifi"          // wifi | bluetooth
    property var current: null            // connected device object or null
    property bool powerOn: true
    property bool scanning: false
    property bool connecting: false
    property bool disconnecting: false
    property string statusHint: ""        // extra status (error, connecting name, ...)
    property string pendingSsid: ""       // password entry mode for this SSID
    property string password: ""

    signal holdDisconnect()
    signal coreTapped()
    signal passwordSubmit(string text)
    signal passwordCancel()

    readonly property bool showConnected: powerOn && current && !connecting && !disconnecting && pendingSsid === ""
    readonly property bool showPassword: pendingSsid !== ""
    readonly property bool showScanning: powerOn && !current && !connecting && pendingSsid === ""
    readonly property bool showOff: !powerOn

    readonly property real coreSize: Math.min(width, height) * 0.88
    property real breath: 0
    property real pulse: 0
    property real holdFill: 0
    property real spin: 0

    SequentialAnimation on breath {
        running: root.showConnected && root.visible
        loops: Animation.Infinite
        NumberAnimation { from: 0; to: 1; duration: Motion.loop(3600); easing.type: Easing.InOutSine }
        NumberAnimation { from: 1; to: 0; duration: Motion.loop(3600); easing.type: Easing.InOutSine }
        onRunningChanged: if (!running) root.breath = 0
    }
    SequentialAnimation on pulse {
        running: (root.showScanning || root.connecting) && root.visible
        loops: Animation.Infinite
        NumberAnimation { from: 0; to: 1; duration: Motion.loop(root.scanning ? 900 : 1600); easing.type: Easing.InOutSine }
        NumberAnimation { from: 1; to: 0; duration: Motion.loop(root.scanning ? 900 : 1600); easing.type: Easing.InOutSine }
        onRunningChanged: if (!running) root.pulse = 0
    }
    NumberAnimation on spin {
        running: (root.connecting || root.disconnecting) && root.visible
        loops: Animation.Infinite
        from: 0; to: 360; duration: 1100
    }

    NumberAnimation {
        id: holdUp
        target: root; property: "holdFill"; from: 0; to: 1
        duration: 780; easing.type: Easing.InOutCubic
        onFinished: if (root.holdFill >= 0.99) root.holdDisconnect()
    }
    NumberAnimation {
        id: holdDown
        target: root; property: "holdFill"; to: 0
        duration: 260; easing.type: Easing.OutCubic
    }

    // Halo
    Rectangle {
        anchors.centerIn: parent
        width: root.coreSize + 36
        height: width
        radius: width / 2
        color: root.disconnecting || root.holdFill > 0.05 ? M3.error : M3.primary
        opacity: root.showConnected || root.connecting
            ? (coreMa.containsMouse && root.showConnected ? 0.36 : 0.16) * (1 - root.holdFill * 0.35)
            : 0
        scale: 1 + 0.015 * root.breath
        z: 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms(250) } }
        Behavior on color { ColorAnimation { duration: Motion.ms(250) } }
    }
    Rectangle {
        anchors.centerIn: parent
        width: root.coreSize + 56
        height: width
        radius: width / 2
        color: M3.primary
        opacity: root.showConnected ? 0.07 * (1 + 0.5 * root.breath) : 0
        z: 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms(400) } }
    }

    // Disc
    Rectangle {
        id: disc
        anchors.centerIn: parent
        width: root.coreSize
        height: root.coreSize
        radius: width / 2
        border.width: 2
        border.color: {
            if (root.holdFill > 0.05 || root.disconnecting)
                return Qt.tint(M3.primary, Qt.rgba(M3.error.r, M3.error.g, M3.error.b, 0.55))
            if (root.showConnected || root.connecting || root.showPassword)
                return Qt.lighter(M3.primary, 1.12)
            if (root.scanning)
                return Qt.rgba(M3.primary.r, M3.primary.g, M3.primary.b, 0.4 + 0.4 * root.pulse)
            return M3.outlineVariant
        }
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop {
                position: 0.0
                color: {
                    if (root.holdFill > 0.05 && root.showConnected)
                        return Qt.tint(Qt.lighter(M3.primary, 1.2), Qt.rgba(M3.error.r, M3.error.g, M3.error.b, root.holdFill * 0.55))
                    if (root.showConnected || root.connecting || root.showPassword)
                        return Qt.lighter(M3.primary, 1.16)
                    if (root.scanning)
                        return Qt.tint(M3.surfaceContainerHigh, Qt.rgba(M3.primary.r, M3.primary.g, M3.primary.b, 0.14 + 0.1 * root.pulse))
                    return M3.surfaceContainerHigh
                }
                Behavior on color { ColorAnimation { duration: Motion.ms(280) } }
            }
            GradientStop {
                position: 1.0
                color: {
                    if (root.holdFill > 0.05 && root.showConnected)
                        return Qt.tint(M3.primary, Qt.rgba(M3.error.r, M3.error.g, M3.error.b, root.holdFill * 0.7))
                    if (root.showConnected || root.connecting || root.showPassword)
                        return M3.primary
                    if (root.scanning)
                        return M3.surfaceContainer
                    return M3.surfaceContainer
                }
                Behavior on color { ColorAnimation { duration: Motion.ms(280) } }
            }
        }
        scale: 1 + 0.012 * root.breath
        Behavior on border.color { ColorAnimation { duration: Motion.ms(250) } }

        // Hold liquid
        Canvas {
            id: liquid
            anchors.fill: parent
            visible: root.holdFill > 0.01
            onPaint: {
                const c = getContext("2d")
                const w = width, h = height
                c.clearRect(0, 0, w, h)
                if (root.holdFill <= 0) return
                c.save()
                c.beginPath(); c.arc(w/2, h/2, w/2 - 1, 0, Math.PI * 2); c.clip()
                const top = h * (1 - root.holdFill)
                const amp = 6 * Math.sin(root.holdFill * Math.PI)
                c.beginPath(); c.moveTo(0, h)
                for (let x = 0; x <= w; x += 3)
                    c.lineTo(x, top + amp * Math.sin(x / w * Math.PI * 3 + root.holdFill * 14))
                c.lineTo(w, h); c.closePath()
                const e = M3.error
                c.fillStyle = Qt.rgba(e.r, e.g, e.b, 0.55)
                c.fill(); c.restore()
            }
            Connections {
                target: root
                function onHoldFillChanged() { liquid.requestPaint() }
            }
        }

        // Connecting spinner
        Canvas {
            anchors.fill: parent
            anchors.margins: 5
            visible: root.connecting || root.disconnecting
            rotation: root.spin
            onPaint: {
                const ctx = getContext("2d")
                const w = width, h = height
                ctx.clearRect(0, 0, w, h)
                const cx = w/2, cy = h/2, r = Math.min(w,h)/2 - 3
                const a = M3.primaryText
                ctx.lineCap = "round"; ctx.lineWidth = 3
                ctx.strokeStyle = Qt.rgba(a.r, a.g, a.b, 0.9)
                ctx.beginPath(); ctx.arc(cx, cy, r, -Math.PI/2, -Math.PI/2 + Math.PI * 1.35); ctx.stroke()
                ctx.strokeStyle = Qt.rgba(a.r, a.g, a.b, 0.22)
                ctx.beginPath(); ctx.arc(cx, cy, r, -Math.PI/2 + Math.PI * 1.35, -Math.PI/2 + Math.PI * 2); ctx.stroke()
            }
            Connections {
                target: root
                function onSpinChanged() { parent.requestPaint() }
            }
        }

        // Content
        ColumnLayout {
            anchors.centerIn: parent
            spacing: 4
            width: parent.width - 32

            // Password field
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8
                visible: root.showPassword
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: parent.width
                    text: root.pendingSsid
                    color: M3.primaryText
                    font.family: Appearance.font
                    font.weight: Font.Black
                    font.pixelSize: 13
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                }
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Math.min(150, parent.width)
                    height: 34
                    radius: 10
                    color: Qt.rgba(M3.primaryText.r, M3.primaryText.g, M3.primaryText.b, 0.18)
                    border.width: 1
                    border.color: Qt.rgba(M3.primaryText.r, M3.primaryText.g, M3.primaryText.b, 0.35)
                    TextInput {
                        id: pwd
                        anchors.fill: parent
                        anchors.margins: 8
                        color: M3.primaryText
                        font.family: Appearance.font
                        font.pixelSize: 13
                        echoMode: TextInput.Password
                        passwordCharacter: "•"
                        clip: true
                        focus: root.showPassword
                        onAccepted: root.passwordSubmit(text)
                        Keys.onEscapePressed: root.passwordCancel()
                    }
                }
                Row {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 10
                    Text {
                        text: "Connect"
                        color: M3.primaryText
                        font.family: Appearance.font
                        font.weight: Font.Bold
                        font.pixelSize: 11
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.passwordSubmit(pwd.text)
                        }
                    }
                    Text {
                        text: "Cancel"
                        color: Qt.rgba(M3.primaryText.r, M3.primaryText.g, M3.primaryText.b, 0.7)
                        font.family: Appearance.font
                        font.pixelSize: 11
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.passwordCancel()
                        }
                    }
                }
            }

            // Normal / connected / scanning body
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                visible: !root.showPassword

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !root.disconnecting
                    text: {
                        if (coreMa.containsMouse && root.showConnected && root.holdFill < 0.05)
                            return root.mode === "wifi" ? "󰖪" : "󰂲"
                        if (root.mode === "wifi")
                            return (root.showConnected || root.connecting) ? "󰤨" : "󰤫"
                        return "󰂯"
                    }
                    color: (root.showConnected || root.connecting) ? M3.primaryText : M3.primary
                    font.family: Appearance.font
                    font.pixelSize: (root.showConnected || root.connecting) ? 38 : 34
                    opacity: (root.showConnected || root.connecting) ? 1 : (0.65 + 0.35 * root.pulse)
                }

                Row {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 5
                    visible: root.disconnecting
                    Repeater {
                        model: 3
                        Rectangle {
                            width: 6; height: 6; radius: 3
                            color: M3.primaryText
                            opacity: 0.3 + 0.7 * Math.abs(Math.sin((root.spin / 180 * Math.PI) + index * 0.9))
                        }
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: parent.width
                    visible: root.showConnected || root.connecting
                    text: root.connecting && root.statusHint !== "" ? root.statusHint
                        : (root.current ? root.current.name : "")
                    color: M3.primaryText
                    font.family: Appearance.font
                    font.weight: Font.Black
                    font.pixelSize: 13
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: {
                        if (root.showOff) return "Off"
                        if (root.disconnecting) return "Disconnecting..."
                        if (root.holdFill > 0.05) return "Hold to disconnect"
                        if (root.connecting) return "Connecting..."
                        if (root.showConnected)
                            return coreMa.containsMouse ? "Hold to disconnect" : "Connected"
                        if (root.scanning) return "Scanning..."
                        return root.mode === "wifi" ? "Wi-Fi" : "Bluetooth"
                    }
                    color: (root.showConnected || root.connecting)
                        ? Qt.rgba(M3.primaryText.r, M3.primaryText.g, M3.primaryText.b,
                                  coreMa.containsMouse || root.holdFill > 0.05 ? 1 : 0.78)
                        : M3.surfaceVariantText
                    font.family: Appearance.font
                    font.weight: Font.Bold
                    font.pixelSize: 11
                }
            }
        }

        MouseArea {
            id: coreMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: !root.showPassword
            cursorShape: root.showConnected ? Qt.PointingHandCursor : Qt.ArrowCursor
            onPressed: {
                if (root.showConnected && !root.connecting) {
                    holdDown.stop(); holdUp.restart()
                }
            }
            onReleased: {
                const early = root.holdFill < 0.35
                holdUp.stop(); holdDown.restart()
                if (early && containsMouse) root.coreTapped()
            }
            onCanceled: { holdUp.stop(); holdDown.restart() }
        }
    }
}
