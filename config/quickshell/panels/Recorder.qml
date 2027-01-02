// Recorder: voice note (speech to text), computer sound, short screen clip.
// qs ipc call recorder toggle (choices) | sound | clip; call again to stop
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
    property string mode: "voice"        // voice | sound | clip
    property bool capturing: false       // false while a screen area is still being picked
    readonly property int clipLimit: 30  // seconds
    property string partial: ""          // words still being worked out
    property bool edited: false
    property string textFile: ""

    function saveText() {
        saveTimer.stop()
        if (edited && textFile !== "")
            Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$1" > "$2"', "_", transcript.text, textFile])
        edited = false
    }
    Timer { id: saveTimer; interval: 800; onTriggered: root.saveText() }
    property bool discard: false
    // what the card shows: held while it slides away, so it doesn't change on the way out
    property string view: "recording"
    onPhaseChanged: if (phase !== "idle") view = phase

    function start(kind) {
        if (phase === "recording" || phase === "working" || rec.running || clean.running || stt.running) return
        mode = kind || "voice"; capturing = mode !== "clip"
        file = Quickshell.env("HOME") + "/Recordings/" + ({ voice: "Voice_", sound: "Sound_", clip: "Clip_" })[mode]
             + Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss") + (mode === "clip" ? ".webm" : ".wav")
        saveText(); transcript.clear(); partial = ""; textFile = ""
        result = ""; status = ""; seconds = 0; discard = false
        phase = "recording"
        rec.running = true
        if (mode === "voice") { textFile = file.replace(/\.wav$/, ".txt"); stt.running = true }
    }
    function stop() { if (phase === "recording") { phase = "working"; rec.signal(2) } }
    function close() {
        saveText()
        if (phase === "recording") { discard = true; rec.signal(2) }
        phase = "idle"
        clean.running = false; stt.running = false   // closing also cancels a transcription in progress
    }

    IpcHandler {
        target: "recorder"
        function toggle(): void {
            if (root.phase === "recording") root.stop()
            else if (root.phase === "choose") root.close()
            else if (root.phase !== "working") { root.saveText(); root.phase = "choose" }
        }
        function sound(): void { if (root.phase === "recording") root.stop(); else root.start("sound") }
        function clip(): void { if (root.phase === "recording") root.stop(); else root.start("clip") }
        function close(): void { root.close() }
    }

    Process {
        id: rec
        command: root.mode === "clip"
            ? ["sh", "-c", 'mkdir -p "${1%/*}"; g=$(slurp) || exit 9; command -v wf-recorder >/dev/null || exit 127; echo go; m=$(pactl get-default-sink 2>/dev/null); exec wf-recorder -g "$g" ${m:+--audio="$m.monitor"} -c libvpx -C libopus -x yuv420p -p deadline=realtime -p cpu-used=8 -p b=4M -f "$1"', "_", root.file]
            : ["sh", "-c", 'mkdir -p "${1%/*}"; if [ "$2" = sound ]; then exec pw-record -P "{ stream.capture.sink=true }" --rate 48000 --channels 2 "$1"; fi; exec pw-record --rate 48000 --channels 1 --format s16 "$1"', "_", root.file, root.mode]
        stdout: SplitParser { onRead: root.capturing = true }
        onExited: (code) => {
            if (root.discard) { Quickshell.execDetached(["rm", "-f", root.file]); return }
            if (root.mode === "voice" && root.phase === "recording") stt.running = false
            if (code === 9) { root.phase = "idle"; return }   // area selection cancelled
            if (root.phase === "recording") {
                root.status = root.mode === "clip" ? "Recording failed. Needs wf-recorder and slurp." : "Recording failed. Is pw-record installed?"
                root.phase = "done"; return
            }
            if (root.mode === "voice") {
                if (stt.running) stt.write("stop\n")
                else root.phase = "done"          // speech to text never started
            }
            else { root.status = "Saved to ~/Recordings"; root.phase = "done" }
        }
    }
    Process {   // cut rumble and hiss, even out loudness; skipped without ffmpeg
        id: clean
        command: ["sh", "-c", 'command -v ffmpeg >/dev/null || exit 0; t="${1%.wav}.tmp.wav"; ffmpeg -loglevel error -y -i "$1" -af highpass=f=80,afftdn=nf=-25,loudnorm=I=-18:TP=-2 -ar 48000 -ac 1 -c:a pcm_s16le "$t" && mv "$t" "$1" || rm -f "$t"', "_", root.file]
        onExited: if (root.phase === "working") root.phase = "done"
    }
    Process {
        id: stt
        command: ["sh", "-c", 'py="$HOME/.local/share/tint-stt/bin/python"; [ -x "$py" ] || exit 3; exec "$py" -u "$1" "$2"',
                  "_", Quickshell.shellDir + "/scripts/live-transcribe.py", root.file]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                if (root.phase === "idle") return
                try {
                    const d = JSON.parse(line)
                    if (d.add) transcript.insert(transcript.length, d.add)   // leaves your edits alone
                    root.partial = d.partial
                } catch (e) { console.warn("live-transcribe:", line) }
            }
        }
        stderr: StdioCollector { id: err }
        onExited: (code) => {
            if (root.phase === "idle") return
            root.partial = ""
            if (root.edited) saveTimer.restart()
            const why = err.text.trim().split("\n").pop().split(Quickshell.env("HOME")).join("~").slice(0, 200)
            root.status = code === 3 ? "To set up speech to text, run scripts/setup-stt.sh in your Quickshell folder."
                        : code !== 0 ? "Transcription failed: " + why
                        : root.phase === "working" && transcript.text === "" ? "No speech heard." : ""
            if (root.phase === "working") clean.running = true
        }
    }
    Timer { interval: 1000; repeat: true; running: root.phase === "recording" && root.capturing
        onTriggered: { root.seconds++; if (root.mode === "clip" && root.seconds >= root.clipLimit) root.stop() } }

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
        WlrLayershell.keyboardFocus: root.phase === "done" || root.phase === "choose" || root.mode === "voice" && root.phase !== "idle" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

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
                            SequentialAnimation on opacity {
                                running: root.phase === "recording" && !Preferences.reducedMotion; loops: Animation.Infinite
                                alwaysRunToEnd: true
                                NumberAnimation { to: 0.3; duration: 600 }
                                NumberAnimation { to: 1; duration: 600 }
                            }
                        }
                        Text {
                            x: 28; anchors.verticalCenter: parent.verticalCenter
                            color: M3.surfaceText; font.family: M3.font; font.pixelSize: 15; font.weight: Font.DemiBold
                            text: root.view === "choose" ? "Record" : root.view === "working" ? "Finishing\u2026" : root.view === "done" ? ({ voice: "Voice note", sound: "Sound clip", clip: "Screen clip" })[root.mode]
                                : root.mode === "clip" && !root.capturing ? "Select an area"
                                : Math.floor(root.seconds / 60) + ":" + String(root.seconds % 60).padStart(2, "0")
                        }
                        Row {
                            anchors.right: parent.right
                            spacing: 8
                            Btn { visible: root.view === "recording"; icon: "stop"; bg: M3.error; fg: M3.errorText; onClicked: root.stop() }
                            Btn { visible: root.view === "done" && root.result !== ""; icon: "copy"; bg: M3.primary; fg: M3.primaryText
                                  onClicked: { Quickshell.execDetached(["wl-copy", "--", transcript.text]); root.status = "Copied" } }
                            Btn { visible: root.view === "done"; icon: "play"; onClicked: Quickshell.execDetached([root.mode === "clip" ? "xdg-open" : "pw-play", root.file]) }
                            Btn { visible: root.view === "done"; icon: "mic"; onClicked: root.start("voice") }
                            Btn { visible: root.view === "done"; icon: "rec-sound"; onClicked: root.start("sound") }
                            Btn { visible: root.view === "done"; icon: "rec-clip"; onClicked: root.start("clip") }
                            Btn { icon: "close"; onClicked: root.close() }
                        }
                    }

                    Row {   // what to record
                        visible: root.view === "choose"
                        width: parent.width; spacing: 8
                        Repeater {
                            model: [ { kind: "voice", t: "Voice to text", i: "mic" },
                                     { kind: "sound", t: "Sound", i: "rec-sound" },
                                     { kind: "clip",  t: "Screen clip", i: "rec-clip" } ]
                            delegate: Rectangle {
                                id: choice
                                required property var modelData
                                width: (parent.width - 16) / 3; height: 72; radius: Theme.r(18)
                                color: Theme.alpha(M3.surfaceText, pick.containsMouse ? 0.14 : 0.07)
                                Column {
                                    anchors.centerIn: parent; spacing: 8
                                    LineIcon { anchors.horizontalCenter: parent.horizontalCenter; name: "kc/" + choice.modelData.i; size: 20; color: M3.primary }
                                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: choice.modelData.t
                                           color: M3.surfaceText; font.family: M3.font; font.pixelSize: 12 }
                                }
                                MouseArea { id: pick; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: root.start(choice.modelData.kind) }
                            }
                        }
                    }

                    Row {   // moving bars while recording or transcribing
                        visible: root.view === "recording" || root.view === "working"
                        anchors.horizontalCenter: parent.horizontalCenter
                        height: 28; spacing: 4
                        Repeater {
                            model: 24
                            Rectangle {
                                id: bar
                                required property int index
                                width: 4; radius: 2; height: 6
                                anchors.verticalCenter: parent.verticalCenter
                                color: M3.primary
                                SequentialAnimation on height {
                                    running: (root.phase === "recording" || root.phase === "working") && !Preferences.reducedMotion
                                    loops: Animation.Infinite
                                    PauseAnimation { duration: (bar.index % 8) * 60 }
                                    NumberAnimation { to: 10 + (bar.index * 7) % 18; duration: 260; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: 6; duration: 320; easing.type: Easing.InOutSine }
                                }
                            }
                        }
                    }

                    Flickable {
                        id: scroller
                        visible: root.view !== "choose" && root.mode === "voice" && (root.result !== "" || root.partial !== "")
                        width: parent.width
                        height: Math.min(words.implicitHeight, 180)
                        contentHeight: words.implicitHeight
                        clip: true
                        // follow the newest words unless you are editing
                        onContentHeightChanged: if (!transcript.activeFocus) contentY = Math.max(0, contentHeight - height)
                        Column {
                            id: words
                            width: parent.width; spacing: 4
                            TextEdit {
                                id: transcript
                                width: parent.width
                                visible: text !== ""
                                selectByMouse: true
                                wrapMode: TextEdit.Wrap
                                color: M3.surfaceText; selectionColor: M3.primaryContainer
                                font.family: M3.font; font.pixelSize: 13
                                onTextChanged: {
                                    root.result = text
                                    if (activeFocus) { root.edited = true; if (!stt.running) saveTimer.restart() }
                                }
                                Keys.onEscapePressed: focus = false
                            }
                            Text {   // not settled yet
                                width: parent.width; wrapMode: Text.WordWrap
                                visible: text !== ""
                                text: root.partial
                                color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: 13
                            }
                        }
                    }
                    Text {
                        visible: root.view !== "choose" && root.status !== ""
                        width: parent.width; wrapMode: Text.WordWrap
                        color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: 12
                        text: root.status
                    }
                }
            }
        }
    }
}
