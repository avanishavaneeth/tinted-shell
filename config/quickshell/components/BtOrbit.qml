// BtOrbit.qml - network picker in the ilyamiro / Serpantinum core style
//
// Center: solid circular CORE (not a floating icon).
//   • Connected  → primary-filled disc + halo + icon + SSID + "Connected"
//   • Connecting → primary disc + spinner rings + "Connecting..."
//   • Idle/scan  → surface disc + scanning arcs
//   • Hold on core → liquid fill + "Hold to disconnect" → disconnect
// Sides: network pills stacked left / right (same as before).
//
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import "../core"
import "../components"

Item {
    id: root

    property var devices: []
    property string busyId: ""
    property string pendingId: ""
    property string selectedId: ""
    property string errorText: ""
    property string action: ""
    property string title: "Wi-Fi"
    property bool running: false
    property bool scanning: false

    signal picked(var device)
    signal details(var device)
    signal disconnectRequested(var device)

    readonly property var current: devices.find(d => d.connected) || null
    readonly property string focusId: busyId !== "" ? busyId
        : current ? current.id
        : pendingId !== "" ? pendingId
        : selectedId

    readonly property bool isConnecting: busyId !== "" || pendingId !== ""
    readonly property bool isConnected: current !== null && busyId === ""
    readonly property bool isDisconnecting: isConnecting && action.indexOf("disconnect") >= 0

    readonly property var shown: devices.slice(0, 12)
    readonly property var sideDevices: shown.filter(d => d.id !== focusId)

    readonly property real cx: width / 2
    readonly property real cy: height / 2
    // ilyamiro-scale core - big and readable, not a tiny mark
    readonly property real hubSize: Math.min(168, Math.max(130, Math.min(width, height) * 0.34))
    readonly property real hubR: hubSize / 2

    readonly property real pillW: Math.min(168, Math.max(132, width * 0.24))
    readonly property real pillH: 44
    readonly property real stackGap: 8
    readonly property real sideInset: Math.max(hubR + 36, Math.min(width * 0.30, (width - pillW) / 2 - 10))

    function positionFor(device, keepFocusedSlot) {
        const list = keepFocusedSlot ? shown : sideDevices
        const index = list.findIndex(d => d.id === device.id)
        if (index < 0) return Qt.point(cx, cy)

        const side = index % 2 === 0 ? -1 : 1
        const col = []
        for (let i = 0; i < list.length; i++) {
            if ((i % 2 === 0 ? -1 : 1) === side)
                col.push(i)
        }
        const row = col.indexOf(index)
        const count = col.length
        const totalH = count * pillH + Math.max(0, count - 1) * stackGap
        const top = cy - totalH / 2
        const y = top + row * (pillH + stackGap) + pillH / 2
        const x = cx + side * sideInset
        return Qt.point(x, y)
    }

    // ── Morph progress when focus changes ──────────────────────────────────
    property real progress: 0
    onFocusIdChanged: {
        progress = 0
        if (focusId !== "")
            transition.restart()
        else
            progress = 0
    }
    NumberAnimation {
        id: transition
        target: root
        property: "progress"
        from: 0
        to: 1
        duration: Motion.panel(560)
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Motion.emphasizedDecel
    }

    // Mode-switch crossfade
    property real modeSwap: 1
    property string shownTitle: title
    onTitleChanged: modeSwapAnim.restart()
    SequentialAnimation {
        id: modeSwapAnim
        NumberAnimation {
            target: root; property: "modeSwap"
            to: 0
            duration: Motion.panel(140)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Motion.accel
        }
        ScriptAction { script: root.shownTitle = root.title }
        NumberAnimation {
            target: root; property: "modeSwap"
            to: 1
            duration: Motion.panel(280)
            easing.type: Easing.OutBack
            easing.overshoot: 1.2
        }
    }

    // Soft breathing while connected
    property real breath: 0
    SequentialAnimation {
        running: root.isConnected && !root.isConnecting && root.running
        loops: Animation.Infinite
        NumberAnimation {
            target: root; property: "breath"
            from: 0; to: 1
            duration: Motion.loop(2400)
            easing.type: Easing.InOutSine
        }
        NumberAnimation {
            target: root; property: "breath"
            from: 1; to: 0
            duration: Motion.loop(2400)
            easing.type: Easing.InOutSine
        }
        onRunningChanged: if (!running) root.breath = 0
    }

    // Scanning / idle pulse
    property real idlePulse: 0
    readonly property int pulseMs: root.scanning ? Motion.loop(900) : Motion.loop(2800)
    SequentialAnimation {
        running: root.running && !root.isConnected && !root.isConnecting
        loops: Animation.Infinite
        NumberAnimation {
            target: root; property: "idlePulse"
            from: 0; to: 1
            duration: root.pulseMs
            easing.type: Easing.InOutSine
        }
        NumberAnimation {
            target: root; property: "idlePulse"
            from: 1; to: 0
            duration: root.pulseMs
            easing.type: Easing.InOutSine
        }
        onRunningChanged: if (!running) root.idlePulse = 0
    }

    // Connecting spin
    property real spinAngle: 0
    NumberAnimation {
        running: root.isConnecting && root.running
        loops: Animation.Infinite
        target: root; property: "spinAngle"
        from: 0; to: 360
        duration: 1200
    }

    // Hold-to-disconnect (ilyamiro style)
    property real holdFill: 0
    property bool holdArmed: false
    NumberAnimation {
        id: holdAnim
        target: root; property: "holdFill"
        from: 0; to: 1
        duration: 800
        easing.type: Easing.InOutCubic
        onFinished: {
            if (root.holdFill >= 0.99 && root.current) {
                root.holdArmed = true
                root.disconnectRequested(root.current)
            }
        }
    }
    NumberAnimation {
        id: holdDrain
        target: root; property: "holdFill"
        to: 0
        duration: 280
        easing.type: Easing.OutCubic
    }

    // ═══════════════════════════════════════════════════════════════════════
    //  CORE - solid disc (ilyamiro NetworkCoreLayer pattern)
    // ═══════════════════════════════════════════════════════════════════════
    Item {
        id: coreHost
        anchors.centerIn: parent
        width: root.hubSize
        height: root.hubSize
        z: 20
        scale: (0.92 + 0.08 * root.modeSwap)
               * (1 + 0.03 * root.breath)
               * (root.isConnecting ? 0.97 : 1)
        opacity: root.modeSwap
        Behavior on scale {
            NumberAnimation {
                duration: Motion.panel(320)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Motion.decel
            }
        }

        // Outer halo when connected / connecting
        Rectangle {
            anchors.centerIn: parent
            width: parent.width + 28
            height: width
            radius: width / 2
            color: root.isDisconnecting ? M3.error : M3.primary
            opacity: (root.isConnected || root.isConnecting)
                ? (coreMa.containsMouse && root.isConnected ? 0.38 : 0.18) * (1 - root.holdFill * 0.4)
                : 0
            scale: 1 + 0.04 * root.breath
            z: -2
            Behavior on opacity { ColorAnimation { duration: Motion.ms(250) } }
            Behavior on color { ColorAnimation { duration: Motion.ms(250) } }
        }

        // Soft second halo
        Rectangle {
            anchors.centerIn: parent
            width: parent.width + 48
            height: width
            radius: width / 2
            color: M3.primary
            opacity: root.isConnected ? 0.08 * (1 + 0.5 * root.breath) : 0
            z: -3
            Behavior on opacity { NumberAnimation { duration: Motion.ms(400) } }
        }

        // Main disc
        Rectangle {
            id: centralCore
            anchors.fill: parent
            radius: width / 2
            border.width: 2
            border.color: {
                if (root.isDisconnecting || root.holdFill > 0.05)
                    return Qt.tint(M3.primary, Qt.rgba(M3.error.r, M3.error.g, M3.error.b, 0.5))
                if (root.isConnected || root.isConnecting)
                    return Qt.lighter(M3.primary, 1.15)
                if (root.scanning)
                    return Qt.rgba(M3.primary.r, M3.primary.g, M3.primary.b, 0.45 + 0.35 * root.idlePulse)
                return M3.outlineVariant
            }
            // Gradient fill via layered rects (QML Rectangle gradient)
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop {
                    position: 0.0
                    color: {
                        if (root.holdFill > 0.05 && root.isConnected)
                            return Qt.tint(Qt.lighter(M3.primary, 1.2), Qt.rgba(M3.error.r, M3.error.g, M3.error.b, root.holdFill * 0.55))
                        if (root.isConnected || root.isConnecting)
                            return Qt.lighter(M3.primary, 1.18)
                        if (root.scanning)
                            return Qt.tint(M3.surfaceContainerHigh, Qt.rgba(M3.primary.r, M3.primary.g, M3.primary.b, 0.12 + 0.1 * root.idlePulse))
                        return M3.surfaceContainerHigh
                    }
                    Behavior on color { ColorAnimation { duration: Motion.ms(280) } }
                }
                GradientStop {
                    position: 1.0
                    color: {
                        if (root.holdFill > 0.05 && root.isConnected)
                            return Qt.tint(M3.primary, Qt.rgba(M3.error.r, M3.error.g, M3.error.b, root.holdFill * 0.7))
                        if (root.isConnected || root.isConnecting)
                            return M3.primary
                        if (root.scanning)
                            return M3.surfaceContainer
                        return M3.surfaceContainer
                    }
                    Behavior on color { ColorAnimation { duration: Motion.ms(280) } }
                }
            }
            Behavior on border.color { ColorAnimation { duration: Motion.ms(250) } }

            // Hold liquid fill overlay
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
                    c.beginPath()
                    c.arc(w / 2, h / 2, w / 2 - 1, 0, Math.PI * 2)
                    c.clip()
                    const top = h * (1 - root.holdFill)
                    const amp = 6 * Math.sin(root.holdFill * Math.PI)
                    c.beginPath()
                    c.moveTo(0, h)
                    for (let x = 0; x <= w; x += 3)
                        c.lineTo(x, top + amp * Math.sin(x / w * Math.PI * 3 + root.holdFill * 14))
                    c.lineTo(w, h)
                    c.closePath()
                    const err = M3.error
                    c.fillStyle = Qt.rgba(err.r, err.g, err.b, 0.55)
                    c.fill()
                    c.restore()
                }
                Connections {
                    target: root
                    function onHoldFillChanged() { liquid.requestPaint() }
                }
            }

            // Connecting spinner ring
            Canvas {
                id: spinRing
                anchors.fill: parent
                anchors.margins: 4
                visible: root.isConnecting
                rotation: root.spinAngle
                onPaint: {
                    const ctx = getContext("2d")
                    const w = width, h = height
                    ctx.clearRect(0, 0, w, h)
                    const cx = w / 2, cy = h / 2, r = Math.min(w, h) / 2 - 3
                    const accent = M3.primaryText
                    ctx.lineCap = "round"
                    ctx.lineWidth = 3
                    ctx.strokeStyle = Qt.rgba(accent.r, accent.g, accent.b, 0.85)
                    ctx.beginPath()
                    ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 1.4)
                    ctx.stroke()
                    ctx.strokeStyle = Qt.rgba(accent.r, accent.g, accent.b, 0.25)
                    ctx.beginPath()
                    ctx.arc(cx, cy, r, -Math.PI / 2 + Math.PI * 1.4, -Math.PI / 2 + Math.PI * 2)
                    ctx.stroke()
                }
                Connections {
                    target: root
                    function onSpinAngleChanged() { spinRing.requestPaint() }
                    function onIsConnectingChanged() { spinRing.requestPaint() }
                }
            }

            // Scanning arcs on idle core
            Canvas {
                id: scanArcs
                anchors.centerIn: parent
                width: 56; height: 56
                visible: !root.isConnected && !root.isConnecting && root.shownTitle === "Wi-Fi"
                opacity: 0.55 + 0.45 * root.idlePulse
                onPaint: paintWifiArcs(scanArcs, root.scanning ? (0.4 + 0.6 * root.idlePulse) : 0.75, root.scanning ? root.idlePulse : 0)
                Connections {
                    target: root
                    function onIdlePulseChanged() { scanArcs.requestPaint() }
                    function onScanningChanged() { scanArcs.requestPaint() }
                    function onShownTitleChanged() { scanArcs.requestPaint() }
                }
            }

            // ── Core content (ilyamiro showConnected layout) ───────────────
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 3
                width: parent.width - 28

                // Icon
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !root.isDisconnecting
                    text: {
                        if (coreMa.containsMouse && root.isConnected && root.holdFill < 0.05)
                            return root.shownTitle === "Wi-Fi" ? "󰖪" : "󰂲"
                        if (root.shownTitle === "Wi-Fi")
                            return root.isConnected || root.isConnecting ? "󰤨" : "󰤫"
                        return "󰂯"
                    }
                    color: (root.isConnected || root.isConnecting)
                        ? M3.primaryText
                        : M3.primary
                    font.family: Appearance.font
                    font.pixelSize: root.isConnected || root.isConnecting ? 36 : 32
                    opacity: root.isConnected || root.isConnecting ? 1 : (0.7 + 0.3 * root.idlePulse)
                    Behavior on color { ColorAnimation { duration: Motion.ms(200) } }
                }

                // Loading dots while disconnecting
                Row {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 5
                    visible: root.isDisconnecting
                    Repeater {
                        model: 3
                        Rectangle {
                            width: 6; height: 6; radius: 3
                            color: M3.primaryText
                            opacity: 0.35 + 0.65 * Math.abs(Math.sin((root.spinAngle / 180 * Math.PI) + index * 0.9))
                        }
                    }
                }

                // Network name (SSID / device)
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: parent.width
                    visible: root.isConnected || root.isConnecting
                    horizontalAlignment: Text.AlignHCenter
                    text: {
                        if (root.isConnecting && root.focusId !== "") {
                            const d = root.devices.find(x => x.id === root.focusId)
                            return d ? d.name : (root.current ? root.current.name : "")
                        }
                        return root.current ? root.current.name : ""
                    }
                    color: M3.primaryText
                    font.family: Appearance.font
                    font.weight: Font.Black
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }

                // Status line - the key "normal human" indicator
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: {
                        if (root.isDisconnecting) return "Disconnecting..."
                        if (root.holdFill > 0.05) return "Hold to disconnect"
                        if (root.isConnecting) {
                            return root.action.indexOf("disconnect") >= 0 ? "Disconnecting..." : "Connecting..."
                        }
                        if (root.isConnected) {
                            return coreMa.containsMouse ? "Hold to disconnect" : "Connected"
                        }
                        if (root.scanning) return "Scanning..."
                        return root.shownTitle === "Wi-Fi" ? "Wi-Fi" : "Bluetooth"
                    }
                    color: (root.isConnected || root.isConnecting)
                        ? Qt.rgba(M3.primaryText.r, M3.primaryText.g, M3.primaryText.b,
                                  coreMa.containsMouse || root.holdFill > 0.05 ? 1.0 : 0.78)
                        : M3.surfaceVariantText
                    font.family: Appearance.font
                    font.weight: Font.Bold
                    font.pixelSize: 11
                    Behavior on color { ColorAnimation { duration: Motion.ms(180) } }
                }
            }

            MouseArea {
                id: coreMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: root.isConnected && !root.isConnecting
                    ? Qt.PointingHandCursor : Qt.ArrowCursor
                onPressed: {
                    if (root.isConnected && !root.isConnecting) {
                        holdDrain.stop()
                        holdAnim.restart()
                    }
                }
                onReleased: {
                    const early = root.holdFill < 0.35
                    holdAnim.stop()
                    holdDrain.restart()
                    // short tap → open details for current network
                    if (early && containsMouse && root.current)
                        root.details(root.current)
                }
                onCanceled: {
                    holdAnim.stop()
                    holdDrain.restart()
                }
            }
        }
    }

    // Shared Wi-Fi arc painter
    function paintWifiArcs(canvas, draw, wave) {
        const ctx = canvas.getContext("2d")
        const w = canvas.width, h = canvas.height
        ctx.clearRect(0, 0, w, h)
        if (draw <= 0 && wave <= 0) return

        const cx = w / 2, cy = h / 2 + 5
        const accent = M3.primary
        const rings = [
            { r: 8,  startAt: 0.00, endAt: 0.35 },
            { r: 14, startAt: 0.22, endAt: 0.65 },
            { r: 20, startAt: 0.45, endAt: 1.00 }
        ]
        ctx.lineCap = "round"
        ctx.lineWidth = 2.4

        for (let i = 0; i < rings.length; i++) {
            const ring = rings[i]
            let p = 0
            if (draw >= ring.endAt) p = 1
            else if (draw > ring.startAt)
                p = (draw - ring.startAt) / (ring.endAt - ring.startAt)
            if (wave > 0) {
                const phase = (wave + i * 0.22) % 1
                p = Math.max(p, 0.25 + 0.75 * Math.sin(phase * Math.PI))
            }
            if (p <= 0.01) continue
            ctx.strokeStyle = Qt.rgba(accent.r, accent.g, accent.b, 0.35 + 0.65 * p)
            const span = Math.PI * (0.22 + 0.56 * p)
            ctx.beginPath()
            ctx.arc(cx, cy, ring.r, -Math.PI / 2 - span / 2, -Math.PI / 2 + span / 2)
            ctx.stroke()
        }
        if (draw > 0.05 || wave > 0) {
            ctx.fillStyle = Qt.rgba(accent.r, accent.g, accent.b, 0.9)
            ctx.beginPath()
            ctx.arc(cx, cy + 7, 2.0, 0, Math.PI * 2)
            ctx.fill()
        }
    }

    // ═══════════════════════════════════════════════════════════════════════
    //  Side network pills
    // ═══════════════════════════════════════════════════════════════════════
    Repeater {
        model: root.shown.length

        delegate: Item {
            id: entry
            required property int index
            readonly property var device: root.shown[index]
            readonly property bool focused: device && device.id === root.focusId
            readonly property point side: root.positionFor(device, focused)
            readonly property bool isBusy: device && (device.id === root.busyId || device.id === root.pendingId)
            readonly property bool isError: device && root.errorText !== "" && device.id === root.selectedId
            readonly property bool isLive: device && device.connected

            readonly property real shrink: focused
                ? (root.progress < 0.22 ? 1 - root.progress / 0.22 : 0) : 1
            readonly property real travel: focused
                ? Math.max(0, Math.min(1, (root.progress - 0.22) / 0.46)) : 0
            readonly property real darken: focused
                ? Math.max(0, Math.min(1, (root.progress - 0.45) / 0.23)) : 0

            x: focused ? side.x + (root.cx - side.x) * travel - width / 2 : side.x - width / 2
            y: focused ? side.y + (root.cy - side.y) * travel - height / 2 : side.y - height / 2
            width: focused ? 12 + (root.pillW - 12) * shrink : root.pillW
            height: focused ? 12 + (root.pillH - 12) * shrink : root.pillH
            z: focused ? 30 : (hit.containsMouse ? 8 : 2)

            property real enterOpacity: 1
            opacity: (focused
                ? (root.progress < 0.70 ? 1 : 1 - (root.progress - 0.70) / 0.30)
                : 1) * enterOpacity

            Behavior on x {
                enabled: !entry.focused
                NumberAnimation {
                    duration: Motion.panel(400)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Motion.decel
                }
            }
            Behavior on y {
                enabled: !entry.focused
                NumberAnimation {
                    duration: Motion.panel(400)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Motion.decel
                }
            }

            NumberAnimation {
                id: intro
                target: entry; property: "enterOpacity"
                from: 0; to: 1
                duration: Motion.panel(320)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Motion.decel
            }
            Component.onCompleted: {
                if (!entry.focused) {
                    entry.enterOpacity = 0
                    Qt.callLater(() => intro.start())
                }
            }

            // Pill body - connected gets primary tint (ilyamiro active styling)
            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: {
                    if (entry.focused) {
                        const t = entry.darken
                        return Qt.rgba(1 - t * 0.88, 1 - t * 0.88, 1 - t * 0.88, 1)
                    }
                    if (entry.isError)
                        return Qt.rgba(M3.error.r, M3.error.g, M3.error.b, 0.22)
                    if (entry.isLive)
                        return Qt.tint(M3.primaryContainer, Qt.rgba(M3.primary.r, M3.primary.g, M3.primary.b, 0.18))
                    if (hit.pressed)
                        return Qt.tint(M3.surfaceContainerHigh, Qt.rgba(M3.surfaceText.r, M3.surfaceText.g, M3.surfaceText.b, M3.statePressed))
                    if (hit.containsMouse)
                        return Qt.tint(M3.surfaceContainerHigh, Qt.rgba(M3.surfaceText.r, M3.surfaceText.g, M3.surfaceText.b, M3.stateHover))
                    return M3.surfaceContainerHigh
                }
                border.width: entry.focused ? 0 : (entry.isLive ? 1.5 : 1)
                border.color: entry.isLive
                    ? Qt.rgba(M3.primary.r, M3.primary.g, M3.primary.b, 0.55)
                    : Qt.rgba(1, 1, 1, 0.06)
                Behavior on color { ColorAnimation { duration: Motion.ms(140) } }
                Behavior on border.color { ColorAnimation { duration: Motion.ms(140) } }

                // Connected accent bar
                Rectangle {
                    visible: entry.isLive && !entry.focused
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 5
                    width: 3
                    height: parent.height - 16
                    radius: 1.5
                    color: M3.primary
                }
            }

            Row {
                id: content
                anchors.fill: parent
                anchors.leftMargin: entry.isLive ? 14 : 12
                anchors.rightMargin: 10
                spacing: 8
                opacity: entry.focused ? 0 : 1
                visible: opacity > 0.02

                Item {
                    width: 18; height: 18
                    anchors.verticalCenter: parent.verticalCenter
                    LineIcon {
                        anchors.fill: parent
                        visible: root.title === "Wi-Fi"
                        name: "wifi"
                        color: entry.isLive ? M3.primary : M3.surfaceVariantText
                        size: 18
                    }
                    Text {
                        anchors.fill: parent
                        visible: root.title !== "Wi-Fi"
                        text: "󰂯"
                        color: entry.isLive ? M3.primary : M3.surfaceVariantText
                        font.family: Appearance.font
                        font.pixelSize: 16
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, content.width - 34)
                    spacing: 1
                    Text {
                        width: parent.width
                        text: entry.device ? entry.device.name : ""
                        color: entry.isLive ? M3.primaryContainerText : M3.surfaceText
                        elide: Text.ElideRight
                        font.family: Appearance.font
                        font.pixelSize: M3.bodySmallSize
                        font.weight: entry.isLive ? Font.DemiBold : Font.Medium
                    }
                    Text {
                        width: parent.width
                        visible: text.length > 0
                        text: {
                            if (!entry.device) return ""
                            if (entry.isBusy)
                                return root.action.indexOf("disconnect") >= 0 ? "Disconnecting..." : "Connecting..."
                            if (entry.isError) return root.errorText
                            if (entry.isLive) return "Connected"
                            if (root.title === "Wi-Fi") {
                                const parts = []
                                if (entry.device.signal !== undefined) parts.push(entry.device.signal + "%")
                                if (entry.device.band) parts.push(entry.device.band)
                                if (entry.device.saved) parts.push("Saved")
                                return parts.join(" - ")
                            }
                            return "Available"
                        }
                        color: entry.isError ? M3.error
                             : entry.isLive ? M3.primary
                             : M3.surfaceVariantText
                        elide: Text.ElideRight
                        font.family: Appearance.font
                        font.pixelSize: M3.labelSize
                        font.weight: entry.isLive ? Font.Bold : Font.Normal
                    }
                }
            }

            MouseArea {
                id: hit
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: (mouse) => {
                    if (!entry.device || entry.focused) return
                    if (mouse.button === Qt.RightButton)
                        root.details(entry.device)
                    else
                        root.picked(entry.device)
                }
            }
        }
    }
}
