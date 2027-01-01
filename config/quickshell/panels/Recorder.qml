// Voice recorder with local speech to text.  qs ipc call recorder toggle  (start / stop)
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import "../core"
import "../components"

Scope {
    id: root

    property string phase: "idle"        // idle | recording | working | done
    property string file: ""
    property string result: ""
    property string status: ""
    property int seconds: 0
    property bool discard: false
    // what the card shows: held while it slides away, so it doesn't change on the way out
    property string view: "recording"
    onPhaseChanged: if (phase !== "idle") view = phase

    function start() {
        if (phase === "recording" || phase === "working" || rec.running || stt.running) return
        file = Quickshell.env("HOME") + "/Recordings/Voice_" + Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss") + ".wav"
        result = ""; status = ""; seconds = 0; discard = false
        phase = "recording"
        rec.running = true
    }
    function stop() { if (phase === "recording") { phase = "working"; rec.signal(2) } }
    function close() {
        if (phase === "recording") { discard = true; rec.signal(2) }
        phase = "idle"
        stt.running = false           // closing also cancels a transcription in progress
    }

    IpcHandler {
        target: "recorder"
        function toggle(): void { if (root.phase === "recording") root.stop(); else root.start() }
        function close(): void { root.close() }
    }

    Process {
        id: rec
        command: ["sh", "-c", 'mkdir -p "${1%/*}" && exec pw-record --rate 16000 --channels 1 --format s16 "$1"', "_", root.file]
        onExited: {
            if (root.discard) { Quickshell.execDetached(["rm", "-f", root.file]); return }
            if (root.phase === "recording") { root.status = "Recording failed. Is pw-record installed?"; root.phase = "done"; return }
            stt.running = true
        }
    }
    Process {
        id: stt
        command: ["sh", "-c", 'py="$HOME/.local/share/tint-stt/bin/python"; [ -x "$py" ] || exit 3; exec "$py" "$1" "$2"',
                  "_", Quickshell.shellDir + "/scripts/transcribe.py", root.file]
        stdout: StdioCollector { id: out }
        stderr: StdioCollector { id: err }
        onExited: (code) => {
            if (root.phase !== "working") return
            root.result = out.text.trim()
            // last line of the error, with the home folder (your user name) hidden for streaming
            const why = err.text.trim().split("\n").pop().split(Quickshell.env("HOME")).join("~").slice(0, 200)
            root.status = code === 3 ? "Audio saved. To set up speech to text, run scripts/setup-stt.sh in your Quickshell folder."
                        : code !== 0 ? "Audio saved, but transcription failed: " + why : root.result === "" ? "No speech heard." : ""
            if (code !== 0 && code !== 3) console.warn("transcribe.py:", err.text)
            root.phase = "done"
        }
    }
    Timer { interval: 1000; repeat: true; running: root.phase === "recording"; onTriggered: root.seconds++ }

    component Btn: Rectangle {
        id: btn
        property string icon
        property color bg: Theme.alpha(M3.surfaceText, 0.08)
        property color fg: M3.surfaceText
        signal clicked()
        width: 40; height: 40; radius: Theme.circle(height); color: bg
        scale: area.pressed ? 0.96 : 1
        Behavior on scale { NumberAnimation { duration: Motion.ms(120) } }
        StateLayer { radius: btn.radius; tint: btn.fg; hovered: area.containsMouse; pressed: area.pressed }
        LineIcon { anchors.centerIn: parent; name: "kc/" + btn.icon; size: 18; color: btn.fg }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.clicked() }
    }

    PanelFlag { name: "recorder"; open: root.phase !== "idle" }

    PanelWindow {
        id: panel
        visible: root.phase !== "idle" || morph.t > 0
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        mask: Region { item: root.phase !== "idle" ? slot : null }
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell:recorder"
        WlrLayershell.keyboardFocus: root.phase === "done" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        // Bottom centre: flush with the edge when Slide is on, floating above it when off.
        Item {
            id: slot
            width: Math.min(380, parent.width - 48)
            height: col.implicitHeight + 28
            x: (parent.width - width) / 2
            y: parent.height - height - (BarSettings.slide ? 0 : 24)
            Behavior on height { NumberAnimation { duration: Motion.panel(260); easing.type: Easing.OutCubic } }
        }

        // Not registered with PanelSwitcher: a recording stays up while other panels open and close.
        MorphReveal {
            id: morph
            anchors.fill: parent
            name: "recorder"
            shown: root.phase !== "idle"
            originItem: slot
            screenName: panel.screen ? panel.screen.name : ""
            slideFrom: "bottom"
            forceSlide: true

            SlideSurface { target: card; edge: "bottom" }

            Rectangle {
                id: card
                x: slot.x
                y: slot.y
                width: slot.width
                height: slot.height
                radius: Theme.r(28)
                color: "transparent"
                FloatSurface { fill: M3.surfaceContainer }
                clip: BarSettings.slide
                focus: true
                Keys.onEscapePressed: root.close()

                Column {
                    id: col
                    x: 14; y: 14
                    width: parent.width - 28
                    spacing: 12

                    Item {
                        width: parent.width; height: 40
                        Rectangle {
                            x: 6; anchors.verticalCenter: parent.verticalCenter
                            width: 10; height: 10; radius: 5
                            color: root.view === "recording" ? M3.error : M3.primary
                        }
                        Text {
                            x: 28; anchors.verticalCenter: parent.verticalCenter
                            color: M3.surfaceText; font.family: M3.font; font.pixelSize: 15; font.weight: Font.DemiBold
                            text: root.view === "working" ? "Transcribing\u2026" : root.view === "done" ? "Voice note"
                                : Math.floor(root.seconds / 60) + ":" + String(root.seconds % 60).padStart(2, "0")
                        }
                        Row {
                            anchors.right: parent.right
                            spacing: 8
                            Btn { visible: root.view === "recording"; icon: "stop"; bg: M3.error; fg: M3.errorText; onClicked: root.stop() }
                            Btn { visible: root.view === "done" && root.result !== ""; icon: "copy"; bg: M3.primary; fg: M3.primaryText
                                  onClicked: { Quickshell.execDetached(["wl-copy", "--", root.result]); root.status = "Copied" } }
                            Btn { visible: root.view === "done"; icon: "play"; onClicked: Quickshell.execDetached(["pw-play", root.file]) }
                            Btn { visible: root.view === "done"; icon: "mic"; onClicked: root.start() }
                            Btn { icon: "close"; onClicked: root.close() }
                        }
                    }

                    Flickable {
                        visible: root.result !== ""
                        width: parent.width
                        height: Math.min(transcript.implicitHeight, 180)
                        contentHeight: transcript.implicitHeight
                        clip: true
                        TextEdit {
                            id: transcript
                            width: parent.width
                            readOnly: true; selectByMouse: true
                            text: root.result
                            wrapMode: TextEdit.Wrap
                            color: M3.surfaceText; selectionColor: M3.primaryContainer
                            font.family: M3.font; font.pixelSize: 13
                        }
                    }
                    Text {
                        visible: root.status !== ""
                        width: parent.width; wrapMode: Text.WordWrap
                        color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: 12
                        text: root.status
                    }
                }
            }
        }
    }
}
