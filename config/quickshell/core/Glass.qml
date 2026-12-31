// Glass.qml - state for the glass surfaces: the compiled shader and the current wallpaper.
// Everything here is idle while Settings > Appearance > Glass is off.
pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import "../core"

Singleton {
    id: root
    property bool built: false
    property string wallpaper: ""
    readonly property bool wanted: BarSettings.glass               // shell surfaces
    readonly property bool wantWindows: BarSettings.glassWindows   // app windows
    readonly property string style: ["normal", "water"].indexOf(BarSettings.glassStyle) >= 0 ? BarSettings.glassStyle : "liquid"
    readonly property bool shown: wanted && !Preferences.solid && (live || active)
    property bool live: false     // true = the compositor plugin draws the glass, windows included
    // the wallpaper shader is the fallback when the plugin is not there
    readonly property bool active: wanted && !live && built && wallpaper !== ""

    property bool again: false
    function apply() {
        // never kill a run that is half way through: run once more after it
        if (plugin.running) { again = true; return }
        plugin.command = ["bash", Quickshell.shellDir + "/scripts/glass-live.sh", wanted ? "on" : "off", wantWindows ? "on" : "off", style]
        plugin.running = true
    }

    function refresh() { if (wanted && !probe.running) probe.running = true }
    onWantedChanged: { apply(); if (wanted) { build.running = true; refresh() } }
    onWantWindowsChanged: apply()
    onStyleChanged: if (wanted || wantWindows) apply()
    Component.onCompleted: {
        apply()   // also when off, so a leftover glass setup is always undone
        if (wanted) { build.running = true; refresh() }
    }

    Process {
        id: plugin
        onExited: (code, status) => {
            if (root.again) { root.again = false; Qt.callLater(root.apply); return }
            root.live = root.wanted && code === 0
            const asked = root.wanted || root.wantWindows
            if (root.wantWindows && code === 3)
                Quickshell.execDetached(["notify-send", "Glass windows need HyprGlass", "Run: hyprpm reload"])
            if (asked && code >= 4)
                Quickshell.execDetached(["notify-send", "Live glass not set up",
                    code === 4 ? "Could not add it to ~/.config/hypr/hyprland.lua" : "Run: hyprctl configerrors"])
        }
    }
    // check again after a reload (the script changes nothing if the file is already right)
    Connections {
        target: Hyprland
        function onRawEvent(event) { if (event.name === "configreloaded" && (root.wanted || root.wantWindows)) root.apply() }
    }

    Process {
        id: build
        command: ["bash", Quickshell.shellDir + "/scripts/build-glass.sh"]
        onExited: (code, status) => {
            root.built = code === 0
            if (code !== 0 && !root.live)
                Quickshell.execDetached(["notify-send", "Glass needs one package", "sudo dnf install qt6-qtshadertools, then toggle Glass again"])
        }
    }
    Process {
        id: probe
        command: ["python3", Quickshell.shellDir + "/scripts/current_wallpaper.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = this.text.trim()
                if (p !== "") root.wallpaper = p
            }
        }
    }
    Timer { interval: 4000; repeat: true; running: root.wanted; onTriggered: root.refresh() }
    Connections { target: Theme; function onCBgChanged() { root.refresh() } }
}
