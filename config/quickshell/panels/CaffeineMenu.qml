// Caffeine: keep the screen awake for a while.  qs ipc call caffeine toggle | off | on <minutes>
// (minutes 0 = until you switch it off)
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import "../core"
import "../components"

Scope {
    id: root
    property bool opened: false
    // second lock for logind's own idle action (the Wayland one covers swayidle / hypridle)
    Process {
        running: CaffeineState.active
        command: ["systemd-inhibit", "--what=idle", "--who=Quickshell", "--why=Caffeine", "sleep", "infinity"]
    }
    // the Wayland inhibitor needs a mapped window: one invisible pixel that takes no clicks
    PanelWindow {
        id: pin
        visible: CaffeineState.active
        implicitWidth: 1; implicitHeight: 1
        anchors { top: true; left: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region {}
        WlrLayershell.namespace: "quickshell:caffeine-pin"
        IdleInhibitor { window: pin; enabled: CaffeineState.active }
    }

    onOpenedChanged: opened ? PanelSwitcher.open("caffeine") : PanelSwitcher.close("caffeine")
    Connections {
        target: PanelSwitcher
        function onActiveChanged() { if (PanelSwitcher.active !== "caffeine" && root.opened) root.opened = false }
    }
    IpcHandler {
        target: "caffeine"
        function toggle(): void { root.opened = !root.opened }
        function close(): void { root.opened = false }
        function on(m: int): void { CaffeineState.set(Math.max(0, m)) }
        function off(): void { CaffeineState.set(-1) }
    }

    SlideCard {
        name: "caffeine"
        edge: "right"
        opened: root.opened
        cardWidth: 400
        cardHeight: 270
        onDismissed: root.opened = false

        Row {
            x: 18; y: 16; spacing: 10
            LineIcon {
                name: "ui/back"; size: 20; color: M3.surfaceText
                MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: root.opened = false }
            }
            Text { text: "CAFFEINE"; color: M3.surfaceText; font.family: M3.font; font.pixelSize: 13; font.weight: Font.Bold; font.letterSpacing: 1.1 }
        }
        Rectangle {
            x: 40; y: 70; width: 96; height: 96; radius: 48
            color: CaffeineState.active ? M3.primaryContainer : "transparent"
            border.width: 2; border.color: CaffeineState.active ? M3.primary : M3.outlineVariant
            LineIcon { anchors.centerIn: parent; name: "ui/cup"; size: 46; color: CaffeineState.active ? M3.primaryContainerText : M3.surfaceText }
        }
        Column {
            x: 160; y: 92; width: parent.width - 180; spacing: 4
            Text { text: CaffeineState.active ? "On" : "Off"; color: M3.surfaceText; font.family: M3.font; font.pixelSize: 30; font.weight: Font.Bold }
            Text { width: parent.width; wrapMode: Text.WordWrap; text: CaffeineState.left(); color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: 12 }
        }
        Segmented {
            x: 14; y: parent.height - height - 18; width: parent.width - 28
            options: [{ label: "Off", value: -1 }, { label: "15m", value: 15 }, { label: "30m", value: 30 }, { label: "1h", value: 60 },
                      { label: "2h", value: 120 }, { label: "4h", value: 240 }, { label: "\u221e", value: 0 }]
            current: CaffeineState.minutes
            onPicked: v => CaffeineState.set(v)
        }
    }
}
