pragma Singleton
import Quickshell
import "../core"
import "../components"
import "../bar"
import "../panels"
import "../focus"
import "../widgets"
import "../stage"
import "../lock"

Singleton {
    // Panels that don't go through PanelSwitcher report here (see PanelFlag.qml).
    property var openFlags: []
    function setFlag(name, on) {
        if (on === openFlags.includes(name)) return
        openFlags = on ? openFlags.concat([name]) : openFlags.filter(n => n !== name)
    }
    // True while any panel or menu is up: desktop widgets step aside.
    readonly property bool panelOpen: PanelSwitcher.active !== "" || openFlags.length > 0

    property bool unread: false             // set by NotificationCenter, read by the bar
    property bool hubOpen: false            // Focus hub is showing: the Focus launcher steps aside
    readonly property bool stageEnabled: true
    readonly property string panel: ""
    readonly property int bandH: 0
    readonly property var focusedScreen:
        Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
}
