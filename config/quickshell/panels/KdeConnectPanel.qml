import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls
import "../core"
import "../components"

// KDE Connect drawer: qs ipc call kdeconnect toggle
Scope {
    id: root

    property bool opened: false
    property var devices: []
    property string selected: ""
    property string note: ""
    readonly property var current: devices.find(d => d.id === selected) || null
    readonly property string helper: Quickshell.env("HOME") + "/.config/quickshell/scripts/kdeconnectctl.py"

    onOpenedChanged: {
        if (opened) { PanelSwitcher.open("kdeconnect"); note = ""; reload() }
        else PanelSwitcher.close("kdeconnect")
    }
    Connections {
        target: PanelSwitcher
        function onActiveChanged() { if (PanelSwitcher.active !== "kdeconnect" && root.opened) root.opened = false }
    }
    IpcHandler {
        target: "kdeconnect"
        function toggle() { root.opened = !root.opened }
        function open() { root.opened = true }
        function close() { root.opened = false }
    }

    function parse(text) {
        try { return JSON.parse(text) } catch (e) { return { ok: false, error: "KDE Connect did not answer" } }
    }
    function reload() { if (!lister.running) lister.running = true }
    function run(cmd, extra) {
        if (actor.running) return
        const args = ["python3", helper, cmd]
        if (cmd !== "refresh") args.push(selected)
        if (extra !== undefined) args.push(extra)
        note = "Working\u2026"
        actor.command = args
        actor.running = true
    }

    Process {
        id: lister
        command: ["python3", root.helper, "list"]
        stdout: StdioCollector { id: listOut }
        onExited: {
            const r = root.parse(listOut.text)
            if (!r.ok) { root.note = r.error; return }
            if (JSON.stringify(r.devices) !== JSON.stringify(root.devices)) root.devices = r.devices
            if (!r.devices.some(d => d.id === root.selected))
                root.selected = r.devices.length ? r.devices[0].id : ""
        }
    }
    Process {
        id: actor
        stdout: StdioCollector { id: actOut }
        onExited: {
            const r = root.parse(actOut.text)
            root.note = r.ok ? (r.message || "") : r.error
            root.reload()
        }
    }
    Timer { interval: 4000; repeat: true; running: root.opened; onTriggered: root.reload() }

    readonly property bool usable: current !== null && current.paired && current.reachable

    component Txt: Text {
        color: M3.surfaceText
        font.family: M3.font
        font.pixelSize: 13
        elide: Text.ElideRight
    }
    // Quiet press feedback only: a slight dim and 3% shrink, no bounces.
    component Press: Rectangle {
        id: press
        signal clicked()
        property color base: Theme.alpha(M3.surfaceText, 0.07)
        color: base
        scale: area.pressed ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: Motion.ms(120) } }
        StateLayer { radius: press.radius; hovered: area.containsMouse; pressed: area.pressed }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: press.clicked() }
    }
    component Round: Press {
        property string icon
        width: 32; height: 32; radius: Theme.circle(height)
        LineIcon { anchors.centerIn: parent; name: "kc/" + parent.icon; size: 16; color: M3.surfaceText }
    }
    component Action: Press {
        property string icon
        property string label
        height: 84; radius: Theme.r(20)
        Column {
            anchors.centerIn: parent
            spacing: 8
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 36; height: 36; radius: Theme.circle(height); color: M3.primaryContainer
                LineIcon { anchors.centerIn: parent; name: "kc/" + icon; size: 18; color: M3.primaryContainerText }
            }
            Txt { anchors.horizontalCenter: parent.horizontalCenter; text: label; font.pixelSize: 12 }
        }
    }
    // one line of an inset grouped list
    component ListRow: Press {
        property string icon
        property string label
        property color tint: M3.surfaceText
        width: parent ? parent.width : 0; height: 46
        base: "transparent"; radius: Theme.r(16)
        LineIcon { x: 16; anchors.verticalCenter: parent.verticalCenter; name: "kc/" + parent.icon; size: 18; color: parent.tint }
        Txt { x: 48; anchors.verticalCenter: parent.verticalCenter; text: parent.label; color: parent.tint }
        LineIcon { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                   name: "kc/chevron"; size: 14; color: M3.surfaceVariantText }
    }

    PanelWindow {
        id: panel
        visible: root.opened || morph.t > 0
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        mask: Region { item: root.opened ? bodySlot : null }
        color: "transparent"
        WlrLayershell.namespace: "quickshell:kdeconnect"
        WlrLayershell.keyboardFocus: root.opened ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        Item {
            id: bodySlot
            x: BarSettings.slide ? parent.width - width : (parent.width - width) / 2
            y: (parent.height - height) / 2
            width: 360
            height: column.implicitHeight + 40
            Behavior on height { NumberAnimation { duration: Motion.ms(220); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
        }

        MorphReveal {
            id: morph
            anchors.fill: parent
            name: "kdeconnect"
            slideFrom: "right"
            shown: root.opened
            originItem: bodySlot
            screenName: panel.screen ? panel.screen.name : ""

            SlideSurface { target: body; edge: "right" }

            Rectangle {
                id: body
                x: bodySlot.x
                y: bodySlot.y
                width: bodySlot.width
                height: bodySlot.height
                radius: Theme.r(28)
                color: "transparent"
                FloatSurface { fill: M3.surface }
                focus: root.opened
                clip: true
                Keys.onEscapePressed: root.opened = false

                Column {
                    id: column
                    x: 20; y: 20
                    width: parent.width - 40
                    spacing: 12

                    Item {
                        width: parent.width; height: 44
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 80
                            spacing: 2
                            Txt { width: parent.width; text: root.current ? root.current.name : "Phone"; font.pixelSize: 20; font.weight: Font.DemiBold }
                            Txt {
                                color: M3.surfaceVariantText; font.pixelSize: 12
                                text: {
                                    const d = root.current
                                    if (!d) return "No device"
                                    if (!d.reachable) return "Offline"
                                    if (!d.paired) return "Not paired"
                                    return "Connected" + (d.battery >= 0 ? "  \u00b7  " + d.battery + "%" + (d.charging ? " charging" : "") : "")
                                }
                            }
                        }
                        Row {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: 8
                            Round { icon: "refresh"; onClicked: root.run("refresh") }
                            Round { icon: "close"; onClicked: root.opened = false }
                        }
                    }

                    // device switcher, only when there is a choice
                    Flow {
                        visible: root.devices.length > 1
                        width: parent.width; spacing: 6
                        Repeater {
                            model: root.devices
                            Press {
                                required property var modelData
                                width: Math.min(name.implicitWidth, 140) + 24; height: 30; radius: Theme.circle(height)
                                base: modelData.id === root.selected ? M3.primaryContainer : Theme.alpha(M3.surfaceText, 0.07)
                                Txt { id: name; anchors.centerIn: parent; width: Math.min(implicitWidth, 140); text: modelData.name; font.pixelSize: 12 }
                                onClicked: root.selected = modelData.id
                            }
                        }
                    }

                    Txt {
                        visible: root.devices.length === 0
                        width: parent.width; wrapMode: Text.WordWrap; color: M3.surfaceVariantText
                        text: "Open KDE Connect on your phone, on the same Wi-Fi."
                    }

                    Row {
                        visible: root.usable
                        spacing: 8
                        Action { width: (column.width - 16) / 3; icon: "ring"; label: "Find"; onClicked: root.run("ring") }
                        Action { width: (column.width - 16) / 3; icon: "ping"; label: "Ping"; onClicked: root.run("ping") }
                        Action { width: (column.width - 16) / 3; icon: "clip"; label: "Clipboard"; onClicked: root.run("clipboard") }
                    }

                    Rectangle {
                        visible: root.usable
                        width: parent.width; height: group.implicitHeight
                        radius: Theme.r(20); color: Theme.alpha(M3.surfaceText, 0.05)
                        Column {
                            id: group
                            width: parent.width
                            ListRow { icon: "file"; label: "Send file"; onClicked: root.run("file") }
                            ListRow { icon: "folder"; label: "Browse phone"; onClicked: root.run("browse") }
                            ListRow { icon: "unlink"; label: "Unpair"; tint: M3.error; onClicked: root.run("unpair") }
                        }
                    }

                    TextField {
                        id: field
                        visible: root.usable
                        width: parent.width; height: 44
                        leftPadding: 16; rightPadding: 48
                        placeholderText: "Send a link or text"
                        placeholderTextColor: M3.surfaceVariantText
                        color: M3.surfaceText
                        font.family: M3.font; font.pixelSize: 13
                        background: Rectangle { radius: Theme.circle(height); color: Theme.alpha(M3.surfaceText, 0.07) }
                        function send() { if (text.trim()) { root.run("send", text.trim()); text = "" } }
                        onAccepted: send()
                        Keys.onEscapePressed: root.opened = false
                        Round { anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                visible: field.text !== ""; icon: "send"; onClicked: field.send() }
                    }

                    Row {
                        visible: root.current !== null && !root.current.paired && root.current.reachable
                        spacing: 8
                        Press {
                            width: (column.width - 8) / 2; height: 44; radius: Theme.circle(height); base: M3.primary
                            Txt { anchors.centerIn: parent; color: M3.primaryText; font.weight: Font.DemiBold
                                  text: root.current && root.current.incoming ? "Accept" : "Pair" }
                            onClicked: root.run(root.current.incoming ? "accept" : "pair")
                        }
                        Press {
                            visible: root.current !== null && root.current.incoming === true
                            width: (column.width - 8) / 2; height: 44; radius: Theme.circle(height)
                            Txt { anchors.centerIn: parent; text: "Decline" }
                            onClicked: root.run("reject")
                        }
                    }

                    Txt { visible: root.note !== ""; width: parent.width; wrapMode: Text.WordWrap
                          horizontalAlignment: Text.AlignHCenter; color: M3.surfaceVariantText; font.pixelSize: 12; text: root.note }
                }
            }
        }
    }
}
