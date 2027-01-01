// SlideCard.qml - a panel card with the shell's slide look. Slides from `edge` (bottom | right).
import Quickshell
import Quickshell.Wayland
import QtQuick
import "../core"
import "../components"

PanelWindow {
    id: win
    required property string name
    property bool opened: false
    property string edge: "bottom"
    property real cardWidth: 400
    property real cardHeight: 300
    property bool grabKeyboard: false
    default property alias content: card.data
    signal dismissed()
    signal shown()

    screen: ShellState.focusedScreen
    visible: opened || morph.t > 0
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    mask: Region { item: win.opened ? slot : null }
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:" + win.name
    WlrLayershell.keyboardFocus: !opened ? WlrKeyboardFocus.None
        : grabKeyboard ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

    onOpenedChanged: if (opened) focusTimer.restart()
    Timer { id: focusTimer; interval: 60; onTriggered: { card.forceActiveFocus(); win.shown() } }

    Item {
        id: slot
        width: Math.min(win.cardWidth, parent.width - 32)
        height: Math.min(win.cardHeight, parent.height - 80)
        x: win.edge === "right" ? parent.width - width - (BarSettings.slide ? 0 : 12) : (parent.width - width) / 2
        y: win.edge === "right" ? 64 : parent.height - height - (BarSettings.slide ? 0 : 16)
    }

    MorphReveal {
        id: morph
        anchors.fill: parent
        name: win.name
        shown: win.opened
        originItem: slot
        screenName: win.screen ? win.screen.name : ""
        slideFrom: win.edge
        forceSlide: true

        SlideSurface { target: card; edge: win.edge }

        Rectangle {
            id: card
            x: slot.x; y: slot.y; width: slot.width; height: slot.height
            radius: Theme.r(28)
            color: "transparent"
            FloatSurface { fill: M3.surfaceContainer }
            clip: BarSettings.slide
            Keys.onEscapePressed: win.dismissed()
        }
    }
}
