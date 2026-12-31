// PanelFlag.qml - put one inside a panel so ShellState knows when it is up.
import QtQuick
import "../core"

QtObject {
    required property string name
    property bool open: false
    onOpenChanged: ShellState.setFlag(name, open)
    Component.onCompleted: ShellState.setFlag(name, open)
    // a panel switched off in Settings is destroyed: don't leave its flag behind
    Component.onDestruction: ShellState.setFlag(name, false)
}
