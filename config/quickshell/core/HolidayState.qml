// HolidayState.qml - what day it is, which holiday presets are on, and whether to show them.
// Shared by panels/HolidayLayer.qml (desktop) and the Holidays page of the settings menu.
pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "../core"
import "HolidayPresets.js" as HP

Singleton {
    id: root

    readonly property var presets: HP.list
    property var todayIds: []
    property int night: 1                  // Hanukkah candle count
    property string preview: ""            // temporary "try it" override
    property bool playing: false           // snow play mode (the whole screen takes input)
    property string snoozedOn: ""          // "hide for today"
    property bool cardOpen: false          // the card opened from the bar
    property var next: null                // {id, days}
    readonly property string today: Qt.formatDate(clock.date, "yyyy-MM-dd")

    readonly property var active: presets.filter(p => preview !== "" ? p.id === preview
                                                                    : todayIds.indexOf(p.id) >= 0)
    // A preview always shows. Otherwise: the master switch, and never during DND or Focus.
    readonly property bool visible: active.length > 0 && (preview !== ""
        || (Preferences.holidaysEnabled && !Preferences.dnd && !Preferences.focusMode && snoozedOn !== today))
    readonly property int candles: preview === "hanukkah" ? 8 : night

    // Snowball building is reserved for Christmas. Confetti holidays stay light and particle-only.
    readonly property bool canBuild: active.some(p => p.id === "christmas")
    function play() {
        if (!visible) return
        if (canBuild && !Preferences.holidayPile) Preferences.set("holidayPile", true)
        cardOpen = false
        playing = true
    }

    signal celebrate()
    signal sweep()                        // clear the drift

    function tryOut(id) {
        preview = id
        previewEnd.restart()
        Qt.callLater(root.celebrate)
    }
    function stopPreview() { previewEnd.stop(); preview = ""; playing = false }
    function setEnabled(v) {
        snoozedOn = ""
        if (!v) stopPreview()
        Preferences.set("holidaysEnabled", v)
        if (v) Qt.callLater(root.celebrate)
    }
    function snooze() { stopPreview(); snoozedOn = today }

    onVisibleChanged: if (!visible) { playing = false; cardOpen = false }
    Timer { id: previewEnd; interval: 25000; onTriggered: root.stopPreview() }

    // Minute clock: catches midnight and waking from sleep.
    SystemClock { id: clock; precision: SystemClock.Minutes }
    onTodayChanged: dates.running = true
    readonly property date now: clock.date

    Process {
        id: dates
        running: true
        command: ["python3", Quickshell.shellPath("scripts/holidays.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                let r
                try { r = JSON.parse(text) } catch (e) { return }
                const changed = r.ids.join() !== root.todayIds.join()
                root.night = Math.max(1, r.night)
                root.next = r.next
                if (changed) { root.todayIds = r.ids; Qt.callLater(root.celebrate) }
            }
        }
    }
}
