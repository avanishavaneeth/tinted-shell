// VisualizerWidget.qml - live audio spectrum widget for the desktop widget tray.
// Uses CAVA's real frequency data; it is not a simulated equalizer animation.
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import QtQuick
import "../core"
import "../components"

Item {
    id: w
    property var host: null
    property var spectrum: Array(48).fill(0)
    property bool available: false

    readonly property var player: {
        const list = Mpris.players.values
        for (let i = 0; i < list.length; i++)
            if (list[i].isPlaying) return list[i]
        return list.length > 0 ? list[0] : null
    }
    readonly property bool playing: player !== null && player.isPlaying

    function acceptFrame(line) {
        const values = line.trim().split(";").filter(value => value.trim().length > 0)
        if (!values.length) return
        const next = []
        for (let i = 0; i < 48; i++) {
            const sourceIndex = Math.min(values.length - 1, Math.floor(i * values.length / 48))
            next.push(Math.max(0, Math.min(1, (Number(values[sourceIndex]) || 0) / 8)))
        }
        spectrum = next
        available = true
    }

    Process {
        id: cava
        command: ["cava", "-p", Quickshell.shellDir + "/cava.conf"]
        running: w.visible && w.playing
        stdout: SplitParser { onRead: data => w.acceptFrame(data) }
        onRunningChanged: {
            if (!running) {
                w.spectrum = Array(48).fill(0)
                w.available = false
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: NothingStyle.corner
        color: M3.a(M3.surfaceContainer, BarSettings.panelAlpha)
        layer.enabled: Glass.active
        layer.smooth: true
        layer.mipmap: true
        layer.textureSize: Qt.size(width * 2, height * 2)
        layer.effect: GlassEffect {}
    }

    Item {
        id: spectrumArea
        anchors.fill: parent
        anchors.margins: 18

        Row {
            anchors.fill: parent
            spacing: Math.max(2, width / 160)
            Repeater {
                model: 48
                Item {
                    required property int index
                    width: (spectrumArea.width - (47 * spectrumArea.width / 160)) / 48
                    height: spectrumArea.height
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: Math.max(3, parent.height * (0.06 + (w.spectrum[index] || 0) * 0.94))
                        radius: Math.min(width / 2, 4)
                        color: Colors.wallAccent
                        opacity: 0.35 + (w.spectrum[index] || 0) * 0.65
                        Behavior on height { NumberAnimation { duration: Motion.widget(75); easing.type: Easing.OutCubic } }
                        Behavior on opacity { NumberAnimation { duration: Motion.widget(100) } }
                    }
                }
            }
        }
    }
}
