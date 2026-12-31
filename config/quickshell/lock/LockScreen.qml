import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import "../core"
import "../components"
import "../bar"
import "../panels"
import "../focus"
import "../widgets"
import "../stage"
import "../lock"

Scope {
    id: root

    property bool locked: false
    property string password: ""
    property int failTick: 0
    property bool unlocking: false      // playing the expand animation
    onLockedChanged: if (locked) unlocking = false
    Timer { id: release; interval: 950; onTriggered: root.locked = false }
    property string wallpaper: ""

    // Keep the SDDM "tinted" theme on the same colours, font and wallpaper as the lock screen.
    // Does nothing until the theme is installed and its files are writable.
    readonly property string sddmConf: "[General]"
        + "\nbg=" + Qt.tint(Theme.cBg, Theme.alpha(Theme.cOnWallAccent, 0.22))
        + "\nfg=" + Theme.cFg
        + "\naccent=" + Qt.tint(Theme.cFg, Theme.alpha(Theme.cOnWallAccent, 0.55))
        + "\nbutton=" + Theme.cOnWallAccent
        + "\nbuttonText=" + Theme.cBg
        + "\nsurface=" + Theme.cSurface2
        + "\nfontFamily=" + Appearance.font
        + "\nwallpaper=assets/wallpaper.jpg"
    onSddmConfChanged: sddmDelay.restart()
    onWallpaperChanged: sddmDelay.restart()
    Timer { id: sddmDelay; interval: 1500; running: true; onTriggered: sddmSync.running = true }
    Process {
        id: sddmSync
        command: ["sh", "-c", "d=/usr/share/sddm/themes/tinted; [ -w \"$d/theme.conf\" ] || exit 0; "
            + "printf '%s\\n' \"$1\" > \"$d/theme.conf\"; [ -f \"$2\" ] && cp \"$2\" \"$d/assets/wallpaper.jpg\"",
            "sh", root.sddmConf, root.wallpaper]
    }

    // qs ipc call lock lock   (same name your power menu, clock drawer and hypridle already use)
    IpcHandler {
        target: "lock"
        function lock(): void { root.locked = true }
    }

    // Colours come straight from your Theme singleton (theme.json + the matugen
    // theme.wallpaper.json), so the lock screen always matches the rest of the shell.
    // The wallpaper path is written by ~/.local/bin/wallpaper-sync.
    FileView {
        path: Quickshell.env("HOME") + "/.cache/wallpaper/path"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const nextWallpaper = text().trim()
            if (nextWallpaper.length > 0 && nextWallpaper !== root.wallpaper)
                root.wallpaper = nextWallpaper
        }
    }

    PamContext {
        id: pam
        // NixOS sets RICE_PAM_SERVICE (see nix/module.nix); elsewhere use the bundled file.
        config: Quickshell.env("RICE_PAM_SERVICE") || "password.conf"
        configDirectory: Quickshell.env("RICE_PAM_SERVICE") ? "/etc/pam.d" : Quickshell.shellDir + "/pam"
        onPamMessage: { if (responseRequired) respond(root.password) }
        onCompleted: result => {
            if (result === PamResult.Success) {
                // Play the expand animation, then release the lock.
                root.unlocking = true
                release.restart()
            } else {
                root.failTick++
            }
            root.password = ""
        }
    }



    WlSessionLock {
        locked: root.locked

        WlSessionLockSurface {
            color: Qt.tint(Theme.cBg, Theme.alpha(Theme.cOnWallAccent, 0.22))

            Content {
                id: content
                anchors.fill: parent
                userName: Quickshell.env("USER")
                busy: pam.active
                wallpaper: root.wallpaper
                unlocking: root.unlocking
                onSubmitted: pw => {
                    root.password = pw
                    content.clear()
                    if (!pam.start()) {
                        root.password = ""
                        root.failTick++
                    }
                }
                Component.onCompleted: focusInput()
            }

            Connections {
                target: root
                function onFailTickChanged() { content.showFailure(); content.focusInput() }
                function onLockedChanged() {
                    if (root.locked) {
                        content.clear()
                        content.focusInput()
                    }
                }
            }
        }
    }
}
