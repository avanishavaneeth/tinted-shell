// ConnectionPanel.qml - Wi-Fi and Bluetooth, Material 3 Expressive, safe to open on stream.
// Backend: scripts/connection-helper.py (nmcli / bluetoothctl).
// Network and device names stay hidden until the eye button is pressed, and hide again every
// time the panel closes. IPs, MACs and BSSIDs are never sent to this file's labels at all.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import "../core"
import "../components"
import "../bar"
import "../panels"
import "../components/NetSync.js" as NetSync

Scope {
    id: root

    readonly property string barPosition: BarSettings.activePosition === "bottom" ? "bottom" : "top"
    readonly property bool barAtBottom: barPosition === "bottom"
    property int barEdgeOffset: 72

    property bool opened: false
    property string mode: "wifi"              // wifi | bluetooth
    property bool revealNames: false
    property bool keyboardNav: false

    property bool radio: true
    property bool available: true
    property bool loaded: false               // first answer for this mode has arrived
    property string scanCode: ""
    property string expandedKey: ""
    property bool askPassword: false
    property string confirmKey: ""
    property string busyKey: ""
    property string busyVerb: ""
    property string errorKey: ""
    property string errorCode: ""

    property var aliases: ({})                // key -> "Network 2", stable until the shell restarts
    property var aliasCounts: ({})
    property var request: null
    property string scanKind: ""
    property string wantRescan: ""            // a scan asked for while one was running
    property var pointer: null                // set by the list: is the pointer over it?

    readonly property string helper: Quickshell.shellDir + "/scripts/connection-helper.py"
    readonly property bool scanning: (scanner.running && scanner.rescan === "yes") || discovery.running

    ListModel { id: rows }

    // ───────────── state ─────────────
    function open(m) {
        if (m && m !== mode) switchMode(m)
        if (opened) return
        opened = true
        refresh("no")                         // instant list from the cache...
        if (mode === "wifi") wantRescan = "auto"   // ...then a fresh one
    }

    onOpenedChanged: {
        if (opened) {
            PanelSwitcher.open("connection")
        } else {
            PanelSwitcher.close("connection")
            collapse()
            revealNames = false
            keyboardNav = false
            errorKey = ""; errorCode = ""
            if (discovery.running) discovery.running = false
        }
    }
    Connections {
        target: PanelSwitcher
        function onActiveChanged() {
            if (PanelSwitcher.active !== "connection" && root.opened) root.opened = false
        }
    }

    function switchMode(m) {
        if (mode === m) return
        collapse()
        errorKey = ""; errorCode = ""; scanCode = ""
        if (discovery.running) discovery.running = false
        rows.clear()
        loaded = false
        radio = true; available = true
        mode = m
        if (opened) {
            refresh("no")
            if (m === "wifi") wantRescan = "auto"
        }
    }

    function collapse() { expandedKey = ""; askPassword = false; confirmKey = "" }

    function toggleDrawer(key) {
        const same = expandedKey === key && !askPassword
        collapse()
        if (!same) expandedKey = key
    }

    function aliasFor(item) {
        if (aliases[item.key]) return aliases[item.key]
        let type = "Network"
        if (mode === "bluetooth") {
            const i = String(item.icon || "")
            type = i.indexOf("head") >= 0 ? "Headphones" : i.indexOf("audio") >= 0 ? "Speaker"
                 : i.indexOf("mouse") >= 0 ? "Mouse" : i.indexOf("keyboard") >= 0 ? "Keyboard"
                 : i.indexOf("phone") >= 0 ? "Phone" : i.indexOf("gaming") >= 0 ? "Controller"
                 : i.indexOf("computer") >= 0 ? "Computer" : "Device"
        }
        aliasCounts[type] = (aliasCounts[type] || 0) + 1
        aliases[item.key] = type + " " + aliasCounts[type]
        return aliases[item.key]
    }

    // ───────────── actions ─────────────
    function tap(row) {
        if (busyKey !== "") return
        errorKey = ""; errorCode = ""
        if (row.connected) { toggleDrawer(row.key); return }   // never disconnect by accident
        if (row.kind === "wifi" && !row.known) {
            if (row.enterprise) { errorKey = row.key; errorCode = "enterprise"; return }
            if (row.secure) { askFor(row.key); return }
        }
        act("connect", row.key)
    }

    function askFor(key) {
        confirmKey = ""
        askPassword = true
        expandedKey = key
    }

    function act(verb, key, password, value) {
        if (busyKey !== "" || actor.running) return
        errorKey = ""; errorCode = ""
        collapse()
        busyKey = key
        busyVerb = verb
        request = { kind: mode, verb: verb, key: key, password: password || "", value: value === true }
        actor.command = ["python3", helper, "act"]
        actor.running = true
    }

    function busyLabel() {
        return busyVerb === "connect" ? "Connecting..." : busyVerb === "disconnect" ? "Disconnecting..."
             : busyVerb === "forget" ? "Forgetting..." : "Saving..."
    }

    function errorLabel(code) {
        return ({
            "wrong-password": "Wrong password",
            "need-password": "Password needed",
            "not-found": "Out of range",
            "timeout": "Timed out",
            "denied": "Not allowed",
            "pair-failed": "Pairing failed",
            "unsupported": "Not supported",
            "enterprise": "Set up in nm-connection-editor",
            "missing-tool": "Tool not installed"
        })[code] || "Didn't work"
    }

    function toggleRadio(on) {
        if (radioProc.running || busyKey !== "") return
        collapse()
        radio = on                            // answer the click at once, confirm after
        if (!on) rows.clear()
        radioProc.command = ["python3", helper, "radio", mode, on ? "on" : "off"]
        radioProc.running = true
    }

    // ───────────── scanning ─────────────
    function refresh(rescan) {
        if (scanner.running) {
            if (rescan === "yes" || scanKind !== mode) wantRescan = rescan
            return
        }
        scanKind = mode
        scanner.rescan = rescan
        scanner.command = ["python3", helper, "status", mode].concat(mode === "wifi" ? [rescan] : [])
        scanner.running = true
    }

    function userRefresh() {
        errorKey = ""; errorCode = ""
        if (mode === "wifi") refresh("yes")
        else if (radio && !discovery.running) discovery.running = true
    }

    function answer(text) {
        try { return JSON.parse(String(text).trim()) }
        catch (e) { return { ok: false, code: "failed" } }
    }

    IpcHandler {
        target: "connectionpanel"
        function wifi(): void { root.open("wifi") }
        function bluetooth(): void { root.open("bluetooth") }
        function toggle(): void { if (root.opened) root.opened = false; else root.open(root.mode) }
        function close(): void { root.opened = false }
    }

    Process {
        id: scanner
        property string rescan: "no"
        stdout: StdioCollector { id: scanOut }
        onExited: {
            if (root.scanKind === root.mode) {
                const r = root.answer(scanOut.text)
                if (r.ok) {
                    root.scanCode = ""
                    root.available = r.available !== false
                    if (!radioProc.running) root.radio = r.radio !== false
                    const freeze = root.expandedKey !== "" || (root.pointer !== null && root.pointer.hovered)
                    NetSync.sync(rows, r.items || [], root.mode, root.aliasFor, freeze, root.expandedKey)
                } else {
                    root.scanCode = r.code || "failed"
                }
                root.loaded = true
            }
            const next = root.wantRescan !== "" ? root.wantRescan : root.scanKind !== root.mode ? "no" : ""
            root.wantRescan = ""
            if (next !== "" && root.opened) Qt.callLater(root.refresh, next)
        }
    }

    Process {
        id: actor
        stdinEnabled: true
        stdout: StdioCollector { id: actOut }
        onStarted: {
            write(JSON.stringify(root.request) + "\n")
            root.request = null               // don't keep the password around
        }
        onExited: {
            const r = root.answer(actOut.text)
            const key = root.busyKey
            root.busyKey = ""
            if (!r.ok) {
                root.errorKey = key
                root.errorCode = r.code || "failed"
                if (root.opened && (r.code === "need-password" || r.code === "wrong-password")) root.askFor(key)
            }
            if (root.opened) root.refresh("no")
        }
    }

    Process {
        id: radioProc
        stdout: StdioCollector { id: radioOut }
        onExited: {
            const r = root.answer(radioOut.text)
            if (!r.ok) root.scanCode = r.code || "failed"
            if (!root.opened) return
            root.refresh("no")
            if (root.mode === "wifi" && root.radio) settle.restart()
        }
    }
    // a Wi-Fi card needs a moment after power-on before it can see anything
    Timer { id: settle; interval: 2500; onTriggered: if (root.opened) root.refresh("yes") }

    Process {
        id: discovery
        command: ["python3", root.helper, "discover"]
        onExited: if (root.opened && root.mode === "bluetooth") root.refresh("no")
    }

    Timer {
        interval: discovery.running ? 1500 : 6000
        running: root.opened && root.busyKey === ""
        repeat: true
        onTriggered: root.refresh("auto")
    }

    // ───────────── UI ─────────────
    PanelWindow {
        id: panel
        visible: root.opened || morph.t > 0
        screen: ShellState.focusedScreen
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }
        mask: Region { item: root.opened ? bodySlot : null }
        color: "transparent"
        WlrLayershell.namespace: "quickshell:connection"
        WlrLayershell.keyboardFocus: !root.opened ? WlrKeyboardFocus.None
            : root.askPassword ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

        Item {
            id: bodySlot
            readonly property real wanted: !root.radio || rows.count === 0
                ? 320 : 98 + list.contentHeight + 20
            width: Math.min(400, parent.width - 32)
            height: Math.min(Math.max(wanted, 200), 580, parent.height - root.barEdgeOffset - 32)
            Behavior on height { enabled: morph.t >= 1; NetSpring { token: "spatial" } }
            // flush with the edge when docked, a normal margin when floating
            x: parent.width - width - (BarSettings.slide ? 0 : 12)
            y: root.barAtBottom ? parent.height - root.barEdgeOffset - height : root.barEdgeOffset
        }

        MorphReveal {
            id: morph
            anchors.fill: parent
            name: "connection"
            slideFrom: "right"
            forceSlide: true
            fromBar: false
            shown: root.opened
            originItem: bodySlot
            screenName: panel.screen ? panel.screen.name : ""
            openPivot: Qt.point(1, 0.5)

            SlideSurface { target: body; edge: "right" }

            G2Rect {
                id: body
                x: bodySlot.x; y: bodySlot.y
                width: bodySlot.width; height: bodySlot.height
                radius: Theme.r(28)
                color: "transparent"
                FloatSurface { fill: Colors.bg }

                FocusScope {
                    id: keys
                    anchors.fill: parent
                    focus: true

                    Connections {
                        target: root
                        function onOpenedChanged() { if (root.opened) keys.forceActiveFocus() }
                        function onAskPasswordChanged() { if (!root.askPassword) keys.forceActiveFocus() }
                    }

                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape) {
                            if (root.expandedKey !== "") root.collapse()
                            else root.opened = false
                        } else if (root.askPassword) {
                            return                       // typing a password: leave other keys alone
                        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                            if (!root.keyboardNav) { root.keyboardNav = true; list.currentIndex = 0 }
                            else if (event.key === Qt.Key_Down) list.incrementCurrentIndex()
                            else list.decrementCurrentIndex()
                        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && root.keyboardNav && list.currentItem) {
                            root.tap(list.currentItem)
                        } else if (event.key === Qt.Key_Tab) {
                            root.switchMode(root.mode === "wifi" ? "bluetooth" : "wifi")
                        } else if (event.key === Qt.Key_R) {
                            root.userRefresh()
                        } else return
                        event.accepted = true
                    }

                    // ── header ──
                    Item {
                        id: header
                        x: 12; y: 12
                        width: parent.width - 24
                        height: 40
                        z: 3

                        // connected button group: the pill springs between the two modes
                        Rectangle {
                            width: 112; height: 40
                            radius: Theme.circle(height)
                            color: M3.surfaceContainer
                            Rectangle {
                                x: root.mode === "wifi" ? 3 : 57
                                y: 3; width: 52; height: 34
                                radius: Theme.circle(height)
                                color: M3.primary
                                Behavior on x { NetSpring { token: "fast" } }
                            }
                            Repeater {
                                model: ["wifi", "bluetooth"]
                                Item {
                                    id: tab
                                    required property string modelData
                                    required property int index
                                    x: index * 56
                                    width: 56; height: 40
                                    LineIcon {
                                        anchors.centerIn: parent
                                        name: tab.modelData
                                        size: 19
                                        color: root.mode === tab.modelData ? M3.primaryText : M3.surfaceVariantText
                                        scale: tabArea.pressed ? 0.85 : 1
                                        Behavior on scale { NetSpring { token: "fast" } }
                                    }
                                    MouseArea {
                                        id: tabArea
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.switchMode(tab.modelData)
                                    }
                                }
                            }
                        }

                        Row {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: 4
                            NetIconButton {
                                icon: root.revealNames ? "net-eye" : "net-eye-off"
                                tip: root.revealNames ? "Hide names" : "Show names"
                                selected: root.revealNames
                                onClicked: root.revealNames = !root.revealNames
                            }
                            NetIconButton {
                                icon: "net-refresh"
                                tip: "Scan"
                                spinning: root.scanning
                                enabled: root.radio
                                opacity: enabled ? 1 : M3.stateDisabled
                                onClicked: root.userRefresh()
                            }
                            Item {
                                width: 52; height: 38
                                SettingsSwitch {
                                    anchors.centerIn: parent
                                    checked: root.radio
                                    enabled: root.available && root.busyKey === ""
                                    onToggled: v => root.toggleRadio(v)
                                }
                            }
                            NetIconButton {
                                icon: "net-close"
                                onClicked: root.opened = false
                            }
                        }
                    }

                    // ── what you are looking at (never shows a name) ──
                    Column {
                        id: status
                        x: 20
                        anchors.top: header.bottom
                        anchors.topMargin: 10
                        Text {
                            text: root.mode === "wifi" ? "Wi-Fi" : "Bluetooth"
                            color: Theme.cFg
                            font { family: Appearance.font; pixelSize: 20; weight: Font.DemiBold }
                        }
                        Text {
                            text: !root.available ? "No adapter" : !root.radio ? "Turned off"
                                : root.busyKey !== "" ? root.busyLabel() : root.scanning ? "Scanning..."
                                : rows.count + (root.mode === "wifi" ? (rows.count === 1 ? " network" : " networks")
                                                                    : (rows.count === 1 ? " device" : " devices"))
                            color: M3.surfaceVariantText
                            font { family: Appearance.font; pixelSize: M3.bodySmallSize }
                        }
                    }
                    Rectangle {          // keeps rows readable on clear glass
                        anchors { fill: list; margins: -6 }
                        visible: list.visible
                        radius: Theme.r(20)
                        color: M3.a(Theme.cBg, 0.4)
                    }

                    // ── list ──
                    ListView {
                        id: list
                        anchors {
                            left: parent.left; right: parent.right; top: status.bottom; bottom: parent.bottom
                            leftMargin: 16; rightMargin: 16; topMargin: 12; bottomMargin: 16
                        }
                        clip: true
                        spacing: 3
                        cacheBuffer: 4000         // keep an open password field alive off screen
                        boundsBehavior: Flickable.DragAndOvershootBounds
                        model: rows
                        visible: root.radio && rows.count > 0
                        keyNavigationEnabled: false
                        highlightFollowsCurrentItem: true

                        HoverHandler { id: listHover; parent: list }
                        Component.onCompleted: root.pointer = listHover

                        delegate: NetRow { panel: root }

                        add: Transition {
                            ParallelAnimation {
                                NetSpring { property: "opacity"; from: 0; to: 1; token: "fx" }
                                NetSpring { property: "scale"; from: 0.94; to: 1; token: "spatial" }
                            }
                        }
                        // rows leave the way they came
                        remove: Transition {
                            ParallelAnimation {
                                NetSpring { property: "opacity"; to: 0; token: "fx" }
                                NetSpring { property: "scale"; to: 0.94; token: "fast" }
                            }
                        }
                        move: Transition { NetSpring { properties: "x,y" } NetSpring { property: "opacity"; to: 1 } NetSpring { property: "scale"; to: 1 } }
                        displaced: Transition { NetSpring { properties: "x,y" } NetSpring { property: "opacity"; to: 1 } NetSpring { property: "scale"; to: 1 } }

                        // switching tabs slides in from that tab's side
                        property real shift: 0
                        transform: Translate { x: list.shift }
                        NetSpring { id: slideIn; target: list; property: "shift"; to: 0 }
                        Connections {
                            target: root
                            function onModeChanged() {
                                list.currentIndex = 0
                                list.shift = root.mode === "bluetooth" ? 32 : -32
                                slideIn.restart()
                            }
                        }
                    }

                    // ── empty / off / missing ──
                    Column {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: 40
                        spacing: 14
                        visible: !list.visible

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 72; height: 72
                            radius: root.radio ? Theme.circle(height) : Theme.r(24)
                            color: M3.surfaceContainer
                            Behavior on radius { NetSpring {} }
                            LineIcon {
                                anchors.centerIn: parent
                                name: root.mode
                                size: 32
                                color: M3.surfaceVariantText
                                opacity: root.radio ? 1 : 0.45
                            }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.scanCode !== "" ? root.errorLabel(root.scanCode)
                                : !root.loaded ? "Looking..."
                                : !root.available ? "No adapter"
                                : !root.radio ? "Off"
                                : root.scanning ? "Looking..."
                                : root.mode === "wifi" ? "No networks" : "No devices - tap scan"
                            color: root.scanCode !== "" ? M3.error : M3.surfaceVariantText
                            font.family: Appearance.font
                            font.pixelSize: M3.bodySmallSize
                        }
                    }
                }
            }
        }
    }
}
