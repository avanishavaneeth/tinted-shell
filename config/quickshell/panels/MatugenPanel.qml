import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import "../core"
import "../components"

// Matugen theme menu (Spacious bar chip, or: qs ipc call matugen toggle)
Scope {
    id: root

    property bool opened: false
    property string scheme: "scheme-vibrant"
    readonly property var schemes: [["Vibrant", "vibrant"], ["Spicy", "expressive"], ["Fruity", "fruit-salad"],
        ["Calm", "tonal-spot"], ["True", "fidelity"], ["Content", "content"],
        ["Rainbow", "rainbow"], ["Neutral", "neutral"], ["Mono", "monochrome"]]
    // Keep the original seven choices and add the requested editor palettes.
    readonly property var presets: ["ember", "ocean", "forest", "sakura", "mono", "dracula", "paper",
        "tokyo-night", "catppuccin-mocha", "gruvbox"]
    readonly property var presetLabels: ({
        "tokyo-night": "Tokyo Night",
        "catppuccin-mocha": "Catppuccin Mocha",
        "gruvbox": "Gruvbox"
    })

    property var previews: ({})         // style -> colours from the current wallpaper
    property var presetColors: ({})     // preset -> colours from theme.json
    property string note: ""
    function loadPreviews() { if (!previewer.running) { note = "Reading wallpaper colours\u2026"; previewer.running = true } }
    Process {
        id: previewer
        command: ["python3", Quickshell.shellDir + "/scripts/matugen_preview.py"]
        stdout: StdioCollector { id: previewOut }
        onExited: {
            try {
                const r = JSON.parse(previewOut.text)
                root.previews = r.styles
                root.note = r.error || ""
            } catch (e) { root.note = "Could not read the colours" }
        }
    }
    FileView {                          // new wallpaper -> new colours
        path: Quickshell.env("HOME") + "/.local/state/hypr-wallpaper/current"
        watchChanges: true
        printErrors: false
        onFileChanged: { reload(); if (root.opened) root.loadPreviews() }
    }
    FileView {
        path: Quickshell.shellDir + "/theme.json"
        onLoaded: {
            try {
                const all = JSON.parse(text()).presets, out = {}
                for (const n in all) out[n] = [all[n].onWallAccent, all[n].fg, all[n].surface2, all[n].bg]
                root.presetColors = out
            } catch (e) {}
        }
    }

    onOpenedChanged: {
        if (opened) { PanelSwitcher.open("matugen"); loadPreviews() }
        else PanelSwitcher.close("matugen")
    }
    Connections {
        target: PanelSwitcher
        function onActiveChanged() { if (PanelSwitcher.active !== "matugen" && root.opened) root.opened = false }
    }
    IpcHandler {
        target: "matugen"
        function toggle() { root.opened = !root.opened }
        function close() { root.opened = false }
    }
    FileView {
        path: Quickshell.env("HOME") + "/.local/state/hypr-wallpaper/scheme"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.scheme = text().trim() || "scheme-vibrant"
    }
    // same route as Settings > Matugen: save the style, then re-apply the current wallpaper
    function useScheme(s) {
        scheme = s
        RiceSettings.themectl(["mode", "wallpaper"])
        Quickshell.execDetached(["sh", "-c", "d=$HOME/.local/state/hypr-wallpaper; mkdir -p $d; echo \"$1\" > $d/scheme; exec bash $HOME/.config/hypr/Scripts/wallpaper-next.sh \"$(cat $d/current)\"", "sh", s])
    }

    component Txt: Text {
        color: Colors.fg
        font.family: Appearance.font
        font.pixelSize: 13
    }
    // ---- Caelestia-style list: one row per choice, a two-tone dot, name and a short note ----
    readonly property var notes: ({
        "vibrant": "Bold and saturated", "expressive": "Playful, shifted hues", "fruit-salad": "Sweet, mixed colours",
        "tonal-spot": "Soft Material default", "fidelity": "Stays close to the picture", "content": "Matches what's in the image",
        "rainbow": "Colourful accents on grey", "neutral": "Barely tinted", "monochrome": "Black, white and grey"
    })
    readonly property var entries: Theme.mode === "wallpaper"
        ? schemes.map(x => ({ key: x[1], label: x[0], note: notes[x[1]] || "", colors: previews[x[1]] || [],
                              on: scheme === "scheme-" + x[1] }))
        : presets.map(n => ({ key: n, label: presetLabels[n] || n.charAt(0).toUpperCase() + n.slice(1), note: "Preset",
                              colors: presetColors[n] || [], on: Theme.preset === n }))
    function choose(e) {
        if (!e) return
        if (Theme.mode === "wallpaper") useScheme("scheme-" + e.key)
        else Theme.applyPreset(e.key)
    }

    PanelWindow {
        id: panel
        visible: root.opened || morph.t > 0
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        mask: Region { item: root.opened ? bodySlot : null }
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell:matugen"
        WlrLayershell.keyboardFocus: root.opened ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        Connections {
            target: root
            function onOpenedChanged() { if (root.opened) focusTimer.restart() }
        }
        Timer { id: focusTimer; interval: 60; onTriggered: { list.sync(); body.forceActiveFocus() } }

        // Bottom centre: flush with the edge when Slide is on, floating just above it when off.
        Item {
            id: bodySlot
            width: Math.min(560, parent.width - 48)
            height: Math.min(600, parent.height - 80)
            x: (parent.width - width) / 2
            y: parent.height - height - (BarSettings.slide ? 0 : 16)
        }

        MorphReveal {
            id: morph
            anchors.fill: parent
            name: "matugen"
            slideFrom: "bottom"
            shown: root.opened
            originItem: bodySlot
            screenName: panel.screen ? panel.screen.name : ""
            openY: 40

            SlideSurface { target: body; edge: "bottom" }

            G2Rect {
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
                Keys.onEscapePressed: root.opened = false
                Keys.onUpPressed: list.currentIndex = Math.max(0, list.currentIndex - 1)
                Keys.onDownPressed: list.currentIndex = Math.min(list.count - 1, list.currentIndex + 1)
                Keys.onReturnPressed: root.choose(root.entries[list.currentIndex])
                Keys.onEnterPressed: root.choose(root.entries[list.currentIndex])

                Column {
                    id: header
                    x: 16; y: 16
                    width: parent.width - 32
                    spacing: 12

                    Txt { x: 8; text: "Theme"; font.pixelSize: 22; font.weight: Font.DemiBold }

                    Row {
                        spacing: 8
                        MenuChip { width: (header.width - 8) / 2; label: "From wallpaper"; selected: Theme.mode === "wallpaper"; onClicked: RiceSettings.themectl(["mode", "wallpaper"]) }
                        MenuChip { width: (header.width - 8) / 2; label: "Presets"; selected: Theme.mode === "custom"; onClicked: RiceSettings.themectl(["mode", "custom"]) }
                    }

                    Txt { visible: root.note !== "" && Theme.mode === "wallpaper"; width: parent.width; wrapMode: Text.WordWrap; text: root.note; color: Colors.label2; font.pixelSize: 11 }
                }

                ListView {
                    id: list
                    anchors { left: header.left; right: header.right; top: header.bottom; topMargin: 12; bottom: footer.top; bottomMargin: 12 }
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: false          // no drag or flick: the wheel scrolls, a click picks
                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        property real acc: 0
                        onWheel: e => {         // one wheel notch = one row
                            acc += e.angleDelta.y
                            const rows = Math.trunc(acc / 120)
                            if (rows === 0) return
                            acc -= rows * 120
                            const end = list.originY + Math.max(0, list.contentHeight - list.height)
                            list.contentY = Math.max(list.originY, Math.min(end, list.contentY - rows * 62))
                        }
                    }
                    spacing: 4
                    model: root.entries.length
                    // start on the choice in use
                    function sync() { currentIndex = Math.max(0, root.entries.findIndex(e => e.on)) }
                    highlightMoveDuration: Motion.panel(260)
                    highlightMoveVelocity: -1
                    highlight: Rectangle { radius: Theme.r(20); color: Qt.alpha(Colors.fg, 0.10) }

                    delegate: Item {
                        id: row
                        required property int index
                        readonly property var entry: root.entries[index] || ({ label: "", note: "", colors: [], on: false })
                        width: list.width
                        height: 58

                        // two-tone dot: surface on the left, accent on the right
                        Rectangle {
                            id: dot
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: 38; height: 38; radius: 19
                            color: row.entry.colors[3] || Colors.surface2
                            border.width: 1
                            border.color: Qt.alpha(Colors.fg, 0.2)
                            Item {
                                x: 19; width: 19; height: 38
                                clip: true
                                Rectangle { x: -19; width: 38; height: 38; radius: 19; color: row.entry.colors[0] || Colors.wallAccent }
                            }
                        }
                        Column {
                            anchors { left: dot.right; leftMargin: 14; right: check.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            spacing: 1
                            Txt { width: parent.width; elide: Text.ElideRight; text: row.entry.label; font.pixelSize: 14; font.weight: Font.Medium }
                            Txt { width: parent.width; elide: Text.ElideRight; text: row.entry.note; font.pixelSize: 12; color: Colors.label2 }
                        }
                        Txt {
                            id: check
                            anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                            text: "\u2713"
                            font.pixelSize: 18
                            color: Colors.wallAccent
                            opacity: row.entry.on ? 1 : 0
                            scale: row.entry.on ? 1 : 0.4
                            Behavior on opacity { NumberAnimation { duration: Motion.panel(160) } }
                            Behavior on scale { NumberAnimation { duration: Motion.panel(260); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spring } }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { list.currentIndex = row.index; root.choose(row.entry) }
                        }
                    }
                }

                Row {
                    id: footer
                    anchors { left: header.left; bottom: parent.bottom; bottomMargin: 16 }
                    spacing: 8
                    MenuChip { width: (header.width - 16) / 3; label: "Previous wallpaper"; onClicked: RiceSettings.wallpaper("--prev") }
                    MenuChip { width: (header.width - 16) / 3; label: "Random"; onClicked: RiceSettings.wallpaper("--random") }
                    MenuChip { width: (header.width - 16) / 3; label: "Next wallpaper"; onClicked: RiceSettings.wallpaper("") }
                }
            }
        }
    }
}
