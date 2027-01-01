// BootSound.qml - the startup chime when the shell starts and when the computer wakes.
import Quickshell
import Quickshell.Io
import QtQuick

Scope {
    id: root
    function play(why) { Quickshell.execDetached(["bash", Quickshell.shellDir + "/scripts/boot-sound.sh", why]) }

    // once per shell process, so saving a QML file (hot reload) stays quiet
    Process {
        running: true
        command: ["bash", "-c", 'bash "$1" start "$PPID"', "_", Quickshell.shellDir + "/scripts/boot-sound.sh"]
    }
    // logind announces "PrepareForSleep (false" when the machine wakes up
    Process {
        running: true
        command: ["stdbuf", "-oL", "gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1",
                  "--object-path", "/org/freedesktop/login1"]
        stdout: SplitParser { onRead: line => { if (line.indexOf("PrepareForSleep (false") >= 0) root.play("wake") } }
    }
}
