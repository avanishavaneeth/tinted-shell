import Quickshell
import Quickshell.Wayland
import QtQuick
import "../core"
import "../components"
import "../core/SnowPile.js" as Pile

// Holiday menu (bar ornament, or: qs ipc call holiday menu).
// Uses the same floating sheet, shared choice chips, surface and motion as the other menus.
Scope {
    id: root

    readonly property bool opened: HolidayState.cardOpen
    readonly property var h: HolidayState.active[0] ?? null
    readonly property var nextUp: HolidayState.next
        ? (HolidayState.presets.find(p => p.id === HolidayState.next.id) ?? null) : null

    onOpenedChanged: opened ? PanelSwitcher.open("holiday") : PanelSwitcher.close("holiday")
    Connections {
        target: PanelSwitcher
        function onActiveChanged() { if (PanelSwitcher.active !== "holiday") HolidayState.cardOpen = false }
    }

    component Txt: Text {
        color: Colors.fg
        font.family: Appearance.font
        font.pixelSize: 13
    }

    PanelWindow {
        id: panel
        screen: ShellState.focusedScreen
        visible: root.opened || morph.t > 0
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        mask: Region { item: root.opened ? bodySlot : null }
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell:holiday"
        WlrLayershell.keyboardFocus: root.opened ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        Item {
            id: bodySlot
            x: BarSettings.slide ? parent.width - width : (parent.width - width) / 2
            y: (parent.height - height) / 2
            width: Math.min(400, parent.width)
            height: Math.max(0, Math.min(column.implicitHeight + 40, parent.height - 24))
            Behavior on height { NumberAnimation { duration: Motion.widget(360); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
            Behavior on y { NumberAnimation { duration: Motion.widget(260); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
        }

        MorphReveal {
            id: morph
            anchors.fill: parent
            name: "holiday"
            slideFrom: "right"
            shown: root.opened
            originItem: bodySlot
            screenName: panel.screen ? panel.screen.name : ""

            SlideSurface { target: body; edge: "right" }

            Canvas {                      // the small snowy cap from the supplied preview
                id: capSnow
                property real t: 0
                onTChanged: requestPaint()
                Timer {
                    interval: 33
                    repeat: true
                    running: root.opened && capSnow.visible && !Preferences.reducedMotion
                    onTriggered: capSnow.t = Date.now() % 100000000 / 1000
                }
                x: bodySlot.x + 20
                y: bodySlot.y - height + 3
                width: bodySlot.width - 40
                height: 90
                z: 1
                visible: HolidayState.canBuild && Preferences.holidayPile
                onVisibleChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d")
                    c.reset()
                    Pile.drawCap(c, width, height, t)
                }
            }

            Rectangle {
                id: body
                x: bodySlot.x
                y: bodySlot.y
                width: bodySlot.width
                height: bodySlot.height
                radius: Theme.r(28)
                color: "transparent"
                FloatSurface { fill: Colors.bg }
                focus: root.opened
                clip: true
                Keys.onEscapePressed: HolidayState.cardOpen = false

                Flickable {
                    id: scroll
                    anchors.fill: parent
                    anchors.margins: 20
                    clip: true
                    contentWidth: width
                    contentHeight: column.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    flickDeceleration: 3200
                    maximumFlickVelocity: 3600

                    Column {
                        id: column
                        width: scroll.width
                        spacing: 12

                        Txt { text: "Holidays"; font.pixelSize: 20; font.weight: Font.DemiBold }

                        Rectangle {               // shared tonal inset surface
                            width: parent.width
                            height: today.implicitHeight + 24
                            radius: M3.cornerL
                            color: M3.surfaceContainer
                            border.width: Preferences.bw(1)
                            border.color: M3.a(M3.outline, 0.10)
                            Column {
                                id: today
                                x: 14; y: 12
                                width: parent.width - 28
                                spacing: 5
                                HolidayMascot {
                                    id: charm
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    size: 60
                                    preset: root.h
                                    happy: charmHover.hovered
                                    alive: root.opened && !Preferences.reducedMotion
                                    HoverHandler { id: charmHover }
                                    TapHandler { onTapped: { charm.poke(); HolidayState.celebrate() } }
                                }
                                Txt {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                    font.pixelSize: 16
                                    font.weight: Font.DemiBold
                                    text: HolidayState.active.map(p => p.name).join(" - ")
                                }
                                Txt {
                                    visible: !!root.nextUp
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    font.pixelSize: 11
                                    color: Colors.label2
                                    text: root.nextUp ? "Next: " + root.nextUp.label + (HolidayState.next.days === 1 ? " tomorrow" : " in " + HolidayState.next.days + " days") : ""
                                }
                            }
                        }

                        Txt {
                            width: parent.width
                            text: root.h && root.h.motion === "confetti"
                                ? "Move through the confetti to scatter the pieces."
                                : (HolidayState.canBuild ? "Stir the snow, roll a ball and stack a little snowman." : "Move through the falling pieces to send them drifting.")
                            color: Colors.label2
                            font.pixelSize: 11
                            wrapMode: Text.WordWrap
                        }

                        Txt { text: "Snow and confetti"; color: Colors.label2; font.pixelSize: 11 }
                        Row {
                            width: parent.width
                            spacing: 8
                            Repeater {
                                model: [["Off", "off"], ["Sometimes", "sometimes"], ["Always", "always"]]
                                MenuChip {
                                    required property var modelData
                                    width: (column.width - 16) / 3
                                    label: modelData[0]
                                    selected: Preferences.holidaySnow === modelData[1]
                                    enabled: !!root.h
                                    onClicked: {
                                        Preferences.set("holidaySnow", modelData[1])
                                        if (modelData[1] === "sometimes") Qt.callLater(HolidayState.celebrate)
                                    }
                                }
                            }
                        }

                        Row {
                            width: parent.width
                            spacing: 8
                            MenuChip {
                                width: HolidayState.canBuild ? (column.width - 16) / 3 : (column.width - 8) / 2
                                label: Preferences.holidayTouch ? "Pointer: on" : "Pointer: off"
                                selected: Preferences.holidayTouch
                                onClicked: Preferences.set("holidayTouch", !Preferences.holidayTouch)
                            }
                            MenuChip {
                                visible: HolidayState.canBuild
                                width: (column.width - 16) / 3
                                label: Preferences.holidayPile ? "Pile up: on" : "Pile up: off"
                                selected: Preferences.holidayPile
                                onClicked: Preferences.set("holidayPile", !Preferences.holidayPile)
                            }
                            MenuChip {
                                visible: HolidayState.canBuild
                                width: (column.width - 16) / 3
                                label: "Sweep"
                                onClicked: HolidayState.sweep()
                            }
                            MenuChip {
                                visible: !HolidayState.canBuild
                                width: (column.width - 8) / 2
                                label: "Celebrate"
                                onClicked: HolidayState.celebrate()
                            }
                        }

                        Txt { visible: !!root.h && root.h.id === "christmas"; text: "Ornament"; color: Colors.label2; font.pixelSize: 11 }
                        Row {
                            width: parent.width
                            visible: !!root.h && root.h.id === "christmas"
                            spacing: 8
                            MenuChip { width: (column.width - 8) / 2; label: "Snowflake"; selected: Preferences.holidayCharm === "snowflake"; onClicked: Preferences.set("holidayCharm", "snowflake") }
                            MenuChip { width: (column.width - 8) / 2; label: "Bell"; selected: Preferences.holidayCharm === "bell"; onClicked: Preferences.set("holidayCharm", "bell") }
                        }

                        Row {
                            width: parent.width
                            spacing: 8
                            MenuChip {
                                width: (column.width - 16) / 3
                                label: HolidayState.canBuild ? "Build" : "Play"
                                visible: !Preferences.reducedMotion
                                onClicked: HolidayState.play()
                            }
                            MenuChip { width: (column.width - 16) / 3; label: "Hide today"; onClicked: HolidayState.snooze() }
                            MenuChip {
                                width: (column.width - 16) / 3
                                label: "Settings"
                                onClicked: {
                                    HolidayState.cardOpen = false
                                    Quickshell.execDetached(["qs", "-c", Quickshell.shellDir, "ipc", "call", "settings", "page", "holidays"])
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    visible: scroll.contentHeight > scroll.height + 1
                    anchors.right: parent.right
                    anchors.rightMargin: 5
                    y: scroll.y + scroll.visibleArea.yPosition * scroll.height
                    width: 3
                    height: Math.max(24, scroll.visibleArea.heightRatio * scroll.height)
                    radius: 2
                    color: M3.surfaceVariantText
                    opacity: scroll.movingVertically ? 0.55 : 0.18
                    Behavior on opacity { NumberAnimation { duration: Motion.ms(180) } }
                }
            }
        }
    }
}
