import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import "../core"
import "../components"
import "../bar"
import "../panels"
import "../focus"
import "../widgets"
import "../stage"
import "../lock"

// Quick menu: a round dial of shortcuts with a fan of actions for the highlighted one.
// Look: black disc, rounded petals (the petal wheel), numbered 01-08 and labels around the rim,
// with the actions wrapped around the outside. Outlined line icons.
//   SUPER + middle click  ->  qs ipc call quickmenu toggle
// Hover a ring item (or scroll / use arrow keys / press 1-9), click it or a fanned action to run it.
// Everything it launches already exists: file search, app launcher, Wi-Fi panel, panels, settings, power.
Scope {
    id: root

    PanelFlag { name: "quickmenu"; open: root.windowVisible }

    property bool opened: false
    property bool windowVisible: false
    property int selected: -1           // -1 = nothing chosen, Fedora icon in the middle
    property int action: -1             // keyboard position in the fan, -1 = on the dial
    property bool byKeys: false         // keyboard choices stay put, mouse ones time out
    property bool overActions: false    // pointer is on a side action
    onSelectedChanged: { action = -1; if (opened && selected >= 0) idle.restart() }
    Timer {                             // 1 s without input clears the choice
        id: idle
        interval: 1000
        onTriggered: if (root.opened && !root.overActions && !root.byKeys) root.selected = -1
    }

    function ipc(target, fn, arg) {
        const c = ["qs", "ipc", "call", target, fn]
        if (arg !== undefined) c.push(arg)
        return c
    }
    readonly property string launcher: "bash ~/.config/hypr/Scripts/launcher.sh "

    // each sub-action: { t: label, cmd: [argv] } or { t, fn: function }
    readonly property var allItems: [
        { label: "Files", icon: "folder", subs: [
            { t: "Browse & recent files", cmd: ipc("focushub", "tab", "files") },
            { t: "Quick notes",           cmd: ipc("focushub", "tab", "notes") },
            { t: "Open Obsidian",         cmd: ["python3", FocusState.script, "note-open"] } ] },
        { label: "Apps", icon: "search", subs: [
            { t: "All apps",              cmd: ipc("launcher", "open") },
            { t: "Terminal",              cmd: ["kitty"] },
            { t: "Web browser",           cmd: ["zen-browser"] },
            { t: "File manager",          cmd: ["nautilus"] },
            { t: "Search files",          cmd: ipc("focushub", "tab", "files") },
            { t: "Search the web",        cmd: ipc("launcher", "web") },
            { t: "Run a command",         cmd: ipc("launcher", "run") } ] },
        { label: "Wi-Fi", icon: "wifi", subs: [
            { t: "Wi-Fi",                 cmd: ipc("connectionpanel", "wifi") },
            { t: "Bluetooth",             cmd: ipc("connectionpanel", "bluetooth") } ] },
        { label: "Devices", icon: "devices", subs: [
            { t: "KDE Connect",           cmd: ipc("kdeconnect", "open") },
            { t: "Bluetooth devices",     cmd: ipc("connectionpanel", "bluetooth") } ] },
        { label: "Focus", icon: "timer", subs: [
            { t: FocusState.running ? "Pause timer" : "Start timer", cmd: ipc("focushub", "startstop") },
            { t: "Open Pomodoro",         cmd: ipc("focushub", "tab", "timer") },
            { t: "Work statistics",       cmd: ipc("focushub", "tab", "stats") },
            { t: "Add Pomodoro widget",   cmd: ipc("desktopwidgets", "add", "focus") },
            { t: Preferences.dnd ? "Do Not Disturb: on" : "Do Not Disturb: off", fn: () => Preferences.setMode(Preferences.dnd ? "active" : "dnd") } ] },
        { label: "Panels", icon: "panels", subs: [
            { t: "Clock and weather",     cmd: ipc("clockdrawer", "toggle") },
            { t: "Notifications",         cmd: ipc("notifications", "toggle") },
            { t: "Clipboard",             cmd: ipc("clipboard", "toggle") },
            { t: "Git status",            cmd: ipc("git", "open") },
            { t: "Music",                 cmd: ipc("musicwidget", "toggle") },
            { t: "Wallpapers",            cmd: ipc("wallpaper", "toggle") } ] },
        { label: "Capture", icon: "capture", subs: [
            { t: "Screenshot a region",   cmd: ipc("screenshot", "region") },
            { t: "Screenshot the screen", cmd: ipc("screenshot", "fullscreen") },
            { t: "OBS Studio",            cmd: ["sh", "-c", "command -v obs >/dev/null && exec obs || exec flatpak run com.obsproject.Studio"] },
            { t: "Voice recording",       cmd: ipc("recorder", "toggle") },
            { t: "Sound clip",            cmd: ipc("recorder", "sound") },
            { t: "Screen clip (30 s)",    cmd: ipc("recorder", "clip") } ] },
        { label: "Settings", icon: "settings", subs: [
            { t: "All settings",          cmd: ipc("settings", "toggle") },
            { t: "Appearance",            cmd: ipc("settings", "page", "appearance") },
            { t: "Bar",                   cmd: ipc("settings", "page", "bar") },
            { t: "Weather",               cmd: ipc("settings", "page", "weather") },
            { t: "Display",               cmd: ipc("settings", "page", "display") },
            { t: "Controls",              cmd: ipc("settings", "page", "controls") },
            { t: "Keybinds",              cmd: ipc("settings", "page", "keybinds") } ] },
        { label: "Power", icon: "power", subs: [
            { t: "Power menu",            cmd: ipc("powermenu", "toggle") },
            { t: "Lock screen",           cmd: ipc("lock", "lock") } ] }
    ]
    readonly property var items: allItems
    readonly property int count: items.length
    onCountChanged: if (selected >= count) selected = 0

    // Focus mode uses a slightly smaller dial.
    readonly property bool lean: Preferences.focusMode
    readonly property real discSize: lean ? 540 : 620

    property real reveal: opened ? 1 : 0
    Behavior on reveal {
        NumberAnimation {
            duration: Motion.glide ? (root.opened ? Motion.glideInMs : Motion.glideOutMs)
                : root.opened ? Motion.sheetInMs : Motion.sheetOutMs
            easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.glide ? Motion.glideCurve : root.opened || BarSettings.slide ? Motion.decel : Motion.accel
        }
    }

    function open() { closeTimer.stop(); opened = false; idle.stop(); overActions = false; byKeys = false; action = -1; selected = -1; windowVisible = true; opened = true }
    function close() { opened = false; closeTimer.restart() }
    function toggle() { if (opened) close(); else open() }
    function run(sub) {
        close()
        if (sub.fn) sub.fn()
        else Quickshell.execDetached(sub.cmd)
    }
    function step(d) {
        selected = selected < 0 ? (d > 0 ? 0 : count - 1) : (selected + d + count) % count
        idle.restart()
    }

    function key(event) {
        const k = event.key
        const ok = k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space
        const next = k === Qt.Key_Down || k === Qt.Key_Right || k === Qt.Key_Tab
        const prev = k === Qt.Key_Up || k === Qt.Key_Left || k === Qt.Key_Backtab
        const digit = k >= Qt.Key_1 && k < Qt.Key_1 + count
        if (!(ok || next || prev || digit || k === Qt.Key_Backspace || k === Qt.Key_Escape)) return
        byKeys = true
        event.accepted = true
        const subs = selected >= 0 ? items[selected].subs : []
        if (digit) { selected = k - Qt.Key_1; action = -1 }
        else if (action >= 0) {                       // inside the fan
            if (ok) { if (!event.isAutoRepeat) run(subs[action]) }
            else if (k === Qt.Key_Down || k === Qt.Key_Tab) action = (action + 1) % subs.length
            else if (k === Qt.Key_Up || k === Qt.Key_Backtab) action = (action + subs.length - 1) % subs.length
            else if (k !== Qt.Key_Right) action = -1  // Left, Backspace, Esc: back to the dial
        }
        else if (k === Qt.Key_Escape) close()
        else if (ok) { if (selected >= 0) action = 0 }
        else if (next) step(1)
        else if (prev) step(-1)
    }

    Timer { id: closeTimer; interval: (Motion.glide ? Motion.glideOutMs : Motion.sheetOutMs) + 30; onTriggered: root.windowVisible = false }

    IpcHandler {
        target: "quickmenu"
        function toggle(): void { root.toggle() }
        function open(): void { root.open() }
        function close(): void { root.close() }
    }

    PanelWindow {
        screen: ShellState.focusedScreen
        anchors { top: true; bottom: true; left: true; right: true }
        visible: root.windowVisible
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell:quickmenu"
        WlrLayershell.keyboardFocus: root.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Item {
            id: stage
            anchors.fill: parent
            focus: root.opened
            HoverHandler {          // any mouse movement counts as doing something
                onPointChanged: if (root.selected >= 0) idle.restart()
            }
            Keys.onPressed: event => root.key(event)

            Rectangle {
                anchors.fill: parent
                color: "black"
                opacity: Look.scrim * root.reveal
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.close()
                    onWheel: wheel => root.step(wheel.angleDelta.y < 0 ? 1 : -1)
                }
            }

            Item {
                id: dial
                readonly property real dr: root.discSize / 2
                readonly property real stepDeg: 360 / root.count
                width: root.discSize; height: width
                x: parent.width / 2 - width / 2 - 150
                y: parent.height / 2 - height / 2
                // slides in from the right and fades at the same time
                readonly property real shift: Motion.glide ? (1 - root.reveal) * Motion.glidePx
                    : BarSettings.slide ? (1 - root.reveal) * 220 : 0
                scale: Motion.glide || BarSettings.slide ? 1 : 0.94 + 0.06 * root.reveal
                opacity: Motion.glide ? Motion.glideFade(root.reveal) : Math.min(1, root.reveal * 1.25)
                transformOrigin: Item.Center
                transform: Translate { x: dial.shift }

                // the disc - stays stationary; only the side options hand off
                Rectangle {
                    anchors.fill: parent; radius: width / 2
                    color: Glass.live ? Surface.fill(Look.cardSolid) : Look.cardSolid
                    layer.enabled: Glass.active && !Preferences.solid
                    layer.smooth: true
                    layer.mipmap: true
                    layer.textureSize: Qt.size(width * 2, height * 2)
                    layer.effect: GlassEffect {}
                }

                // labels around the rim, turned to follow the circle and kept upright
                Repeater {
                    model: root.items
                    delegate: Item {
                        id: rim
                        required property var modelData
                        required property int index
                        readonly property real a: -90 + (index + 0.5) * dial.stepDeg
                        readonly property real rad: a * Math.PI / 180
                        readonly property bool on: root.selected === index
                        x: dial.dr + Math.cos(rad) * (dial.dr - 24)
                        y: dial.dr + Math.sin(rad) * (dial.dr - 24)
                        rotation: a + 90 + (Math.sin(rad) > 0.01 ? 180 : 0)
                        Text {
                            anchors.centerIn: parent
                            text: Look.micro(rim.modelData.label)
                            color: rim.on ? Look.ink : Look.inkFaint
                            font.family: Look.font; font.pixelSize: 11; font.letterSpacing: Look.microSpacing
                            font.weight: rim.on ? Font.DemiBold : Font.Normal
                            Behavior on color { ColorAnimation { duration: Motion.panel(240) } }
                        }
                    }
                }

                // the petal wheel
                RadialMenu {
                    id: wheel
                    anchors.centerIn: parent
                    size: root.discSize - 96
                    model: root.items.map(i => ({ id: i.label, label: i.label, iconName: i.icon }))
                    numbered: true
                    showLabels: false
                    centerIcon: root.selected >= 0 ? root.items[root.selected].icon : "logo-" + Distro.logo
                    reveal: Math.min(1, root.reveal * 1.25)
                    onHovered: i => { root.byKeys = false; root.selected = i }
                    onActivated: i => root.run(root.items[i].subs[0])
                }
                Binding { target: wheel; property: "selected"; value: root.selected }
            }

            // actions for the highlighted item, wrapped around the rim.
            // On selection change: current set moves down + fades out,
            // next set comes from above + fades in (vertical handoff).
            Item {
                id: fan
                readonly property real gap: 4
                readonly property real inner: dial.dr + gap
                readonly property real spread: 56 / (inner + 24) * 180 / Math.PI
                x: dial.x + dial.dr
                y: dial.y + dial.dr
                transform: Translate { x: dial.shift }

                // which menu's actions are currently shown (lags selected during handoff)
                property int displaySelected: -1
                // -1 = above (incoming), 0 = settled, 1 = below (outgoing)
                property real handoff: 0

                SequentialAnimation {
                    id: handoffAnim
                    // current set drops down and fades
                    NumberAnimation {
                        target: fan; property: "handoff"; to: 1
                        duration: Motion.panel(140)
                        easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.accel
                    }
                    // swap content, park the new set above
                    ScriptAction {
                        script: {
                            fan.displaySelected = root.selected
                            fan.handoff = -1
                        }
                    }
                    // new set settles in from above
                    NumberAnimation {
                        target: fan; property: "handoff"; to: 0
                        duration: Motion.panel(220)
                        easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel
                    }
                }

                Connections {
                    target: root
                    function onSelectedChanged() {
                        // first open / still closed: snap, no handoff
                        if (!root.opened || root.reveal < 0.9 || Preferences.reducedMotion) {
                            fan.displaySelected = root.selected
                            fan.handoff = 0
                            return
                        }
                        if (fan.displaySelected === root.selected) return
                        handoffAnim.restart()
                    }
                }
                Component.onCompleted: fan.displaySelected = root.selected

                Repeater {
                    model: 7
                    delegate: Item {
                        id: slot
                        required property int index
                        readonly property var sub: (root.items[fan.displaySelected]?.subs[index]) || null
                        readonly property int n: root.items[fan.displaySelected]?.subs.length ?? 0
                        // staggered entrance on open/close
                        readonly property real p: root.opened
                            ? Math.max(0, Math.min(1, root.reveal * 1.5 - 0.15 - index * 0.07))
                            : root.reveal
                        readonly property bool keyed: root.action === index && fan.displaySelected === root.selected
                        readonly property bool lit: ma.containsMouse || keyed
                        property string label: ""
                        function refresh() { label = sub ? sub.t : "" }
                        onSubChanged: refresh()
                        Component.onCompleted: refresh()

                        rotation: (Math.min(index, Math.max(0, n - 1)) - (n - 1) / 2) * fan.spread
                        opacity: (sub ? 1 : 0) * p * (1 - Math.abs(fan.handoff))
                        visible: opacity > 0.01
                        Behavior on rotation {
                            NumberAnimation {
                                duration: Motion.panel(280)
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Motion.decel
                            }
                        }

                        Rectangle {
                            property real nudge: slot.lit && !ma.pressed ? 8 : 0
                            Behavior on nudge {
                                NumberAnimation {
                                    duration: Motion.ms(180)
                                    easing.type: Easing.OutBack
                                    easing.overshoot: 2.5
                                }
                            }
                            scale: ma.pressed ? 0.93 : 1
                            Behavior on scale {
                                NumberAnimation {
                                    duration: Motion.ms(ma.pressed ? 60 : 220)
                                    easing.type: Easing.OutBack
                                    easing.overshoot: 3
                                }
                            }
                            x: fan.inner + (1 - slot.p) * -24 + (Preferences.reducedMotion ? 0 : nudge)
                            // vertical handoff: handoff -1 → above, 0 → settled, 1 → below
                            y: -height / 2 + fan.handoff * 36
                            width: 250; height: 48
                            radius: ma.pressed ? 16 : 24
                            color: slot.lit ? Look.pillOn : Look.card
                            Behavior on color { ColorAnimation { duration: Motion.panel(140) } }
                            Behavior on radius { NumberAnimation { duration: Motion.panel(100) } }
                            Rectangle {
                                anchors.fill: parent; radius: parent.radius; color: Look.card
                                visible: Glass.active && !Preferences.solid && !slot.lit
                                layer.enabled: visible
                                layer.smooth: true
                                layer.mipmap: true
                                layer.textureSize: Qt.size(width * 2, height * 2)
                                layer.effect: GlassEffect {}
                            }
                            Text {
                                anchors.left: parent.left; anchors.leftMargin: 22
                                anchors.right: parent.right; anchors.rightMargin: 44; elide: Text.ElideRight
                                anchors.verticalCenter: parent.verticalCenter
                                text: slot.label
                                color: slot.lit ? Look.pillOnInk : Look.ink
                                font.family: Appearance.font; font.pixelSize: 14
                            }
                            Text {
                                anchors.right: parent.right; anchors.rightMargin: 18
                                anchors.verticalCenter: parent.verticalCenter
                                text: "󰅂"
                                color: slot.lit ? Look.pillOnInk : Look.inkFaint
                                font.pixelSize: 14
                            }
                            MouseArea {
                                id: ma
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                anchors.leftMargin: -parent.nudge
                                enabled: !!slot.sub && Math.abs(fan.handoff) < 0.15
                                onEntered: wheel.tickSound()
                                onContainsMouseChanged: {
                                    root.overActions = containsMouse
                                    if (!containsMouse) idle.restart()
                                }
                                onPressed: wheel.sound("press")
                                onClicked: root.run(slot.sub)
                            }
                        }
                    }
                }
            }
        }
    }
}
