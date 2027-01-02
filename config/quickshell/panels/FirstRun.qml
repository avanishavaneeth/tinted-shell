// Second boot, once: yes / no questions, a review to confirm them, then a tour of the shell.
// The first boot is only recorded. boot.json (scripts/boot-state.py) keeps track.
// Open again with:  qs ipc call setup open   or   qs ipc call setup tour
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Wayland
import QtQuick
import "../core"

Scope {
    id: root
    property bool shown: false
    property int step: 0
    property var answers: ({})
    property bool touring: false
    property int page: 0
    property bool minimal: false
    property bool kernelBattery: false       // from boot-state.py (/sys/class/power_supply)
    readonly property var bat: UPower.displayDevice
    readonly property bool upowerReady: !!bat && bat.ready
    readonly property bool upowerBattery: upowerReady && bat.isLaptopBattery
    readonly property bool batteryDetected: kernelBattery || upowerBattery
    readonly property bool batteryMismatch: upowerReady && kernelBattery !== upowerBattery
    readonly property bool reviewing: step === questions.length
    readonly property string stateScript: Quickshell.shellDir + "/scripts/boot-state.py"
    readonly property var tour: [
        { title: "Getting around", rows: [["Super + Space", "Apps, search, calculator, websites"], ["Super + Esc", "Quick menu"], ["Super + T / F / E", "Terminal, browser, files"], ["Super + 1 to 0", "Workspaces"], ["Alt + F4", "Close window"]] },
        { title: "Panels",         rows: [["Super + Q", "Clock drawer: calendar, music, weather"], ["Super + D", "Notifications"], ["Super + N", "Wi-Fi and Bluetooth"], ["Super + M", "Music"], ["Super + Y", "Phone (KDE Connect)"]] },
        { title: "Tools",          rows: [["Super + B", "Focus Hub: timer, notes, files"], ["Super + Alt + S", "Record voice, sound or screen"], ["Super + X", "Screenshot"], ["Super + C", "Clipboard history"], ["Super + G", "Focus modes"]] },
        { title: "Make it yours",  rows: [["Super + Z", "Settings, including Liquid Glass"], ["Super + U", "Themes"], ["Super + W", "Wallpapers"], ["Super + V", "Arrange desktop widgets"], ["Super + I / P", "Lock, power menu"]] },
        { title: "The bar",        rows: [["Compact", "Shows the clock, with brief workspace and volume pop-ups"], ["Hover", "While music plays, shows the title and artist"],
                                          ["Battery", answers.battery === undefined ? "Appears only while charging or critically low"
                                                      : (answers.battery === batteryDetected)
                                                        ? (batteryDetected ? "Appears only while charging or critically low" : "No battery, so no battery icon")
                                                        : (batteryDetected ? "You said there is none, but the system reports one, so the icon can still appear"
                                                                           : "The system reports no battery, so no icon can be shown")]] }
    ]
    readonly property var questions: [
        { key: "binds",   title: "Use the default key bindings?",  note: "No keeps only the basics: Super+T terminal, Super+Space apps, Super+Z settings, Super+P power, Alt+F4 close." },
        { key: "apps",    title: "Use the suggested default apps?", note: "Code opens in Neovim and PDFs in a PDF reader. This changes your system defaults." },
        { key: "weather", title: "Show the weather?",               note: "Without a saved place, your location is guessed from your IP address." },
        { key: "speech",  title: "Set up voice to text?",           note: "Opens a terminal and downloads a speech model that runs on your computer." },
        { key: "battery", title: batteryDetected ? "A battery was found. Is that right?" : "No battery was found. Is that right?",
          note: batteryMismatch ? "The two checks (kernel and UPower) disagree, so please look carefully."
                : upowerReady ? "Checked twice: with the kernel and with UPower."
                : "Checked with the kernel only. UPower did not answer." }
    ]

    function open() { step = 0; answers = ({}); touring = false; minimal = false; shown = true }
    function showTour() { page = 0; touring = true; shown = true }
    function turn(n) {
        if (page + n >= tour.length) finish()
        else page = Math.max(0, page + n)
    }
    function finish() {
        shown = false
        const args = ["python3", stateScript, "done"]
        // only save the battery answer once it has been confirmed on the review screen
        if (touring && answers.battery !== undefined) args.push("battery=" + (answers.battery ? "yes" : "no"))
        Quickshell.execDetached(args)
    }
    function answer(yes) {
        if (!shown || touring || reviewing) return
        const key = questions[step].key
        // the battery question asks whether detection is right; store whether there is a battery
        const value = key === "battery" ? yes === batteryDetected : yes
        answers = Object.assign({}, answers, { [key]: value })
        step++
    }
    function confirm() {
        if (!shown || touring || !reviewing) return
        apply(); minimal = !answers.binds; showTour()
    }
    function summary() {
        const yn = v => v ? "Yes" : "No"
        return [["Default key bindings", yn(answers.binds)], ["Suggested apps", yn(answers.apps)],
                ["Weather", yn(answers.weather)], ["Voice to text", yn(answers.speech)],
                ["Has a battery", yn(answers.battery)]]
    }
    function apply() {
        const dir = Quickshell.shellDir + "/scripts/"
        Quickshell.execDetached(["sh", "-c", (answers.binds ? 'rm -f' : 'touch') + ' "$HOME/.config/hypr/no-default-binds"; hyprctl reload'])
        if (answers.apps) Quickshell.execDetached(["bash", dir + "set-default-apps.sh"])
        Preferences.set("weatherEnabled", answers.weather)
        if (answers.speech) Quickshell.execDetached(["kitty", "-e", "bash", "-c", 'bash "$1"; echo; read -rp "Press Enter to close"', "_", dir + "setup-stt.sh"])
    }

    Process {
        running: true
        command: ["python3", root.stateScript]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const s = JSON.parse(text)
                    root.kernelBattery = s.batteryDetected
                    if (s.showSetup) root.open()
                }
                catch (e) { console.warn("boot-state:", e) }
            }
        }
    }
    IpcHandler {
        target: "setup"
        function open(): void { root.open() }
        function tour(): void { root.showTour() }
    }

    // Material 3 button: "filled" for the main action, "tonal" for the other choice, "text" for the rest
    component Choice: Rectangle {
        id: btn
        property string label
        property string kind: "text"
        signal picked()
        readonly property color ink: kind === "filled" ? M3.primaryText : kind === "tonal" ? M3.primaryContainerText : M3.primary
        width: Math.max(kind === "text" ? 64 : 92, caption.implicitWidth + 40); height: 40; radius: Theme.r(20)
        color: kind === "filled" ? M3.primary : kind === "tonal" ? M3.primaryContainer : "transparent"
        scale: area.pressed ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: Motion.panel(140) } }
        Rectangle {
            anchors.fill: parent; radius: parent.radius
            color: M3.a(btn.ink, area.pressed ? M3.statePressed : area.containsMouse ? M3.stateHover : 0)
        }
        Text { id: caption; anchors.centerIn: parent; text: btn.label; color: btn.ink
               font.family: M3.font; font.pixelSize: M3.bodySize; font.weight: M3.weightMedium }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.picked() }
    }

    PanelWindow {
        visible: root.shown
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: Qt.rgba(0, 0, 0, 0.45)
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: Math.min(480, parent.width - 40); height: sheet.implicitHeight + 2 * M3.space8
            radius: M3.cornerXL
            color: Theme.alpha(Colors.bg, 0.96)
            border.width: 1; border.color: M3.a(M3.hairline, 0.18)
            clip: true
            focus: true
            Behavior on height { NumberAnimation { duration: Motion.panel(260); easing.type: Easing.OutCubic } }
            Keys.onPressed: e => {
                if (e.isAutoRepeat) return           // a held key must not run through the questions
                if (root.touring) {
                    if (e.key === Qt.Key_Right || e.key === Qt.Key_Return) root.turn(1)
                    else if (e.key === Qt.Key_Left) root.turn(-1)
                    else if (e.key === Qt.Key_Escape) root.finish()
                    else return
                }
                else if (e.key === Qt.Key_Y) root.reviewing ? root.confirm() : root.answer(true)
                else if (e.key === Qt.Key_N) root.answer(false)
                else if (e.key === Qt.Key_Escape) root.finish()
                else if (e.key === Qt.Key_Backspace && root.step > 0) root.step--
                else return
                e.accepted = true
            }

            Column {
                id: sheet
                x: M3.space8; y: M3.space8; width: parent.width - 2 * M3.space8; spacing: M3.space6

                // progress: one thin bar, for the questions and then for the tour
                Column {
                    width: parent.width; spacing: M3.space2
                    Text {
                        text: root.touring ? "Tour  " + (root.page + 1) + " of " + root.tour.length
                              : root.reviewing ? "Review" : "Setup  " + (root.step + 1) + " of " + root.questions.length
                        color: M3.surfaceVariantText; font.family: M3.font; font.pixelSize: M3.labelSize
                    }
                    Rectangle {
                        width: parent.width; height: 4; radius: 2; color: M3.a(M3.surfaceText, 0.12)
                        Rectangle {
                            height: parent.height; radius: 2; color: M3.primary
                            width: parent.width * (root.touring ? (root.page + 1) / root.tour.length
                                                   : Math.min(1, (root.step + 1) / root.questions.length))
                            Behavior on width { NumberAnimation { duration: Motion.panel(260); easing.type: Easing.OutCubic } }
                        }
                    }
                }

                Column {
                    id: middle
                    width: parent.width; spacing: M3.space3
                    NumberAnimation { id: fade; target: middle; property: "opacity"; from: 0; to: 1; duration: Motion.panel(280) }
                    Connections {
                        target: root
                        function onStepChanged() { fade.restart() }
                        function onPageChanged() { fade.restart() }
                        function onTouringChanged() { fade.restart() }
                    }

                    Text {
                        width: parent.width; wrapMode: Text.WordWrap
                        text: root.touring ? root.tour[root.page].title
                              : root.reviewing ? "Check your answers" : root.questions[root.step].title
                        color: M3.surfaceText; font.family: M3.font; font.pixelSize: M3.titleLargeSize; font.weight: M3.weightMedium
                    }
                    Text {
                        visible: text !== ""
                        width: parent.width; wrapMode: Text.WordWrap; lineHeight: M3.lineBody
                        text: root.touring ? (root.minimal ? "You chose basic keys: only Super + T, Space, Z, P, 1 to 0 and Alt + F4 work for now." : "")
                              : root.reviewing ? "Nothing has been changed yet." : root.questions[root.step].note
                        color: root.touring ? M3.primary : M3.surfaceVariantText; font.family: M3.font; font.pixelSize: M3.bodySmallSize
                    }

                    // review list and tour rows share one tonal container
                    Rectangle {
                        visible: root.touring || root.reviewing
                        width: parent.width; height: list.implicitHeight + 2 * M3.space2
                        radius: M3.cornerL; color: M3.surfaceContainer
                        Column {
                            id: list
                            x: M3.space4; y: M3.space2; width: parent.width - 2 * M3.space4
                            Repeater {
                                model: root.touring ? root.tour[root.page].rows : root.reviewing ? root.summary() : []
                                Item {
                                    id: line
                                    required property var modelData
                                    width: list.width; height: Math.max(36, detail.implicitHeight + M3.space3)
                                    Rectangle {
                                        visible: root.touring
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: term.implicitWidth + M3.space4; height: 24; radius: M3.cornerS
                                        color: M3.a(M3.surfaceText, 0.08)
                                    }
                                    Text {
                                        id: term
                                        x: root.touring ? M3.space2 : 0; anchors.verticalCenter: parent.verticalCenter
                                        text: line.modelData[0]; color: M3.surfaceText; font.family: M3.font
                                        font.pixelSize: root.touring ? M3.labelSize : M3.bodySmallSize
                                    }
                                    Text {
                                        id: detail
                                        x: root.touring ? 140 : parent.width - width; anchors.verticalCenter: parent.verticalCenter
                                        width: root.touring ? parent.width - 140 : implicitWidth; wrapMode: Text.WordWrap
                                        text: line.modelData[1]; color: root.touring ? M3.surfaceVariantText : M3.primary
                                        font.family: M3.font; font.pixelSize: M3.bodySmallSize
                                    }
                                }
                            }
                        }
                    }
                }

                // actions: leave on the left, move on from the right
                Item {
                    width: parent.width; height: 40
                    Choice {
                        anchors.left: parent.left
                        label: root.touring ? "Skip tour" : "Skip setup"
                        visible: !root.touring || root.page < root.tour.length - 1
                        onPicked: root.finish()
                    }
                    Row {
                        anchors.right: parent.right; spacing: M3.space2
                        Choice {
                            label: "Back"
                            visible: root.touring ? root.page > 0 : root.step > 0
                            onPicked: root.touring ? root.turn(-1) : root.step--
                        }
                        Choice { label: "No"; kind: "tonal"; visible: !root.touring && !root.reviewing; onPicked: root.answer(false) }
                        Choice {
                            kind: "filled"
                            label: root.touring ? (root.page === root.tour.length - 1 ? "Done" : "Next") : root.reviewing ? "Apply" : "Yes"
                            onPicked: root.touring ? root.turn(1) : root.reviewing ? root.confirm() : root.answer(true)
                        }
                    }
                }
            }
        }
    }
}
