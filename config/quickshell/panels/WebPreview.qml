// Optional embedded mobile-sized web preview for the Quickshell launcher.
import QtQuick
import QtWebEngine

Item {
    id: root
    property string initialUrl: "https://duckduckgo.com/"
    signal closeRequested()

    Rectangle {
        anchors.fill: parent
        radius: 22
        color: "#17191f"
        border.width: 1
        border.color: "#454954"
    }

    Column {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 9

        Row {
            width: parent.width
            height: 34
            spacing: 8
            Rectangle {
                width: 26; height: 26; radius: 13
                color: "#30343d"
                Text { anchors.centerIn: parent; text: "‹"; color: "#f1f2f5"; font.pixelSize: 22 }
                MouseArea { anchors.fill: parent; onClicked: page.goBack() }
            }
            Rectangle {
                width: 26; height: 26; radius: 13
                color: "#30343d"
                Text { anchors.centerIn: parent; text: "›"; color: "#f1f2f5"; font.pixelSize: 22 }
                MouseArea { anchors.fill: parent; onClicked: page.goForward() }
            }
            Rectangle {
                width: 26; height: 26; radius: 13
                color: "#30343d"
                Text { anchors.centerIn: parent; text: "↻"; color: "#f1f2f5"; font.pixelSize: 17 }
                MouseArea { anchors.fill: parent; onClicked: page.reload() }
            }
            Rectangle {
                width: 26; height: 26; radius: 13
                color: "#49333a"
                Text { anchors.centerIn: parent; text: "×"; color: "#ffdce1"; font.pixelSize: 18 }
                MouseArea { anchors.fill: parent; onClicked: root.closeRequested() }
            }
        }

        // The fixed-width viewport deliberately imitates a compact phone screen.
        Item {
            width: Math.min(parent.width, 390)
            height: parent.height - 43
            anchors.horizontalCenter: parent.horizontalCenter

            Rectangle {
                anchors.fill: parent
                radius: 15
                color: "white"
                clip: true
            }
            WebEngineView {
                id: page
                anchors.fill: parent
                url: root.initialUrl
                onLoadingChanged: function(loadRequest) {
                    if (loadRequest.status === WebEngineLoadRequest.LoadFailedStatus)
                        console.warn("Launcher web preview failed to load:", loadRequest.errorString)
                }
            }
        }
    }
}
