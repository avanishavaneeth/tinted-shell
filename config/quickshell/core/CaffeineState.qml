// Shared Caffeine state: the menu and the Profile quick setting both use it.
pragma Singleton
import Quickshell
import QtQuick

Singleton {
    id: c
    property int minutes: -1          // -1 off, 0 forever
    property double until: 0
    property double now: Date.now()
    readonly property bool active: minutes >= 0

    function set(m) {
        now = Date.now()
        until = m > 0 ? now + m * 60000 : 0
        minutes = m
    }
    function left() {
        if (!active) return "The screen may sleep"
        if (minutes === 0) return "Awake until you turn it off"
        const s = Math.max(0, Math.ceil((until - now) / 1000))
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60)
        return "Awake for " + (h ? h + "h " + m + "m" : m + "m " + (s % 60) + "s")
    }
    Timer {
        interval: 1000; repeat: true; running: c.until > 0
        onTriggered: { c.now = Date.now(); if (c.now >= c.until) c.set(-1) }
    }
}
