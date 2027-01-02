// RecordingState.qml - what is recording right now, for the bar indicator.
//   apps using the microphone or capturing video/screen  -> PipeWire (event based)
//   screen and sound recorder programs                   -> one light pgrep every 2 s
//   OBS recording or streaming                           -> reported by the bar
pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import QtQuick

Singleton {
    id: root
    property var programs: []           // names of running recorder programs
    property string obsState: "off"
    property int seconds: 0

    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream)
    PwObjectTracker { objects: root.streams }

    // [{ kind: short word for the bar, who: what is doing it }]
    readonly property var sources: {
        const list = []
        const add = (kind, who) => { if (!list.some(s => s.kind === kind)) list.push({ kind: kind, who: who }) }
        if (["recording", "streaming", "both", "vcam"].indexOf(obsState) >= 0)
            add(obsState === "streaming" ? "Live" : "OBS", "OBS Studio")
        const screen = programs.find(p => p === "wf-recorder" || p === "wl-screenrec" || p.indexOf("gpu-screen") === 0)
        if (screen) add("Screen", screen)
        const sound = programs.find(p => p === "pw-record" || p === "parecord" || p === "arecord")
        if (sound) add("Audio", sound)
        for (const n of streams) {
            const p = n.properties || {}
            const type = p["media.class"] || ""
            // visualisers and volume meters listen to the speakers, they are not recording you
            if (p["stream.capture.sink"] === "true" || p["stream.monitor"] === "true") continue
            const who = p["application.name"] || n.name
            if (/^(cava|pavucontrol)/i.test(who) || /^pw-(record|cat)/.test(who)) continue
            if (type === "Stream/Input/Audio" && !sound) add("Mic", who)
            else if (type === "Stream/Input/Video") add("Video", who)
        }
        return list
    }
    readonly property bool active: sources.length > 0
    readonly property string label: !active ? "" : sources[0].kind + (sources.length > 1 ? " +" + (sources.length - 1) : "")
    readonly property string detail: sources.map(s => s.kind + ": " + s.who).join(", ")
    readonly property string time: {
        const m = Math.floor(seconds / 60), s = seconds % 60
        return m + ":" + (s < 10 ? "0" : "") + s
    }
    onActiveChanged: seconds = 0
    Timer { interval: 1000; repeat: true; running: root.active; onTriggered: root.seconds++ }

    Process {
        id: scan
        command: ["pgrep", "-l", "^(wf-recorder|wl-screenrec|gpu-screen-reco.*|pw-record|parecord|arecord)$"]
        stdout: StdioCollector {
            onStreamFinished: {
                const names = text.trim().split("\n").filter(l => l).map(l => l.split(" ")[1])
                if (names.join() !== root.programs.join()) root.programs = names
            }
        }
    }
    Timer { interval: 2000; repeat: true; running: true; triggeredOnStart: true; onTriggered: scan.running = true }
}
