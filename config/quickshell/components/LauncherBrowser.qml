// Safari-style web preview for the Quickshell launcher: Done + engine switch, page, toolbar.
// The viewport stays narrow so websites use their responsive/mobile layout,
// and everything sits directly on the launcher card (no second panel inside it).
import Quickshell
import QtQuick
import QtWebEngine
import "../core"
import "../components"

Item {
    id: root

    property string provider: "DuckDuckGo"
    property string searchText: ""
    property string addressText: ""
    signal providerSelected(string providerName)
    signal closeRequested()         // back to the launcher results
    signal dismissRequested()       // close the whole launcher

    readonly property var providerList: [
        { name: "Google", label: "Google" },
        { name: "DuckDuckGo", label: "DuckDuckGo" },
        { name: "Wikipedia", label: "Wikipedia" }
    ]

    opacity: 0
    Component.onCompleted: opacity = 1
    Behavior on opacity { NumberAnimation { duration: Motion.ms(220) } }

    function focusPage() { page.forceActiveFocus() }
    function hostOf(u) {
        const m = String(u || "").match(/^https?:\/\/(?:www\.)?([^\/?#]+)/i)
        return m ? m[1] : String(u || "")
    }
    function goBack() {
        if (page.canGoBack) page.goBack()
        else closeRequested()
    }

    function searchUrl(providerName, text) {
        const q = encodeURIComponent(String(text || "").trim())
        if (providerName === "Google") return "https://www.google.com/search?q=" + q
        if (providerName === "Wikipedia") return "https://en.wikipedia.org/w/index.php?search=" + q
        return "https://duckduckgo.com/?q=" + q
    }

    function navigate(raw) {
        const value = String(raw || "").trim()
        if (value === "") return
        let target = value
        if (!/^https?:\/\//i.test(value)) {
            if (/^[\w.-]+\.[a-z]{2,}(\/\S*)?$/i.test(value) && value.indexOf(" ") < 0)
                target = "https://" + value
            else
                target = searchUrl(provider, value)
        }
        addressText = target
        page.url = target
    }

    function search(text) {
        const value = String(text || "").trim()
        if (value === "") return
        searchText = value
        navigate(searchUrl(provider, value))
    }

    function openInBrowser() {
        const target = page.url ? String(page.url) : addressText
        if (!/^https?:\/\//i.test(target)) return
        Qt.openUrlExternally(target)
        dismissRequested()          // otherwise the launcher covers the new tab
    }

    WebEngineProfile {
        id: compactProfile
        offTheRecord: true
        // A narrow viewport plus a mobile user-agent makes sites use their responsive layout.
        httpUserAgent: "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36"
    }

    // Escape leaves the address bar first, then returns to the results.
    Shortcut {
        sequence: "Escape"
        onActivated: { if (addressInput.activeFocus) root.focusPage(); else root.closeRequested() }
    }

    // Borderless icon button: dims and shrinks slightly while pressed, no hover plate.
    component BarButton: Item {
        id: btn
        property string icon: ""
        property color tint: M3.primary
        signal clicked()
        width: 40
        height: 40
        opacity: !enabled ? 0.3 : area.pressed ? 0.45 : area.containsMouse ? 0.75 : 1
        scale: area.pressed ? 0.9 : 1
        Behavior on opacity { NumberAnimation { duration: Motion.ms(120) } }
        Behavior on scale { NumberAnimation { duration: Motion.ms(180); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.spring } }
        LineIcon { anchors.centerIn: parent; name: btn.icon; size: 20; color: btn.tint }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    // ---- top: Done and a segmented engine switch ----
    Item {
        id: header
        width: parent.width
        height: 32

        Text {
            x: 6
            anchors.verticalCenter: parent.verticalCenter
            text: "Done"
            color: M3.primary
            opacity: doneArea.pressed ? 0.45 : 1
            font.family: M3.font
            font.pixelSize: M3.bodySize
            font.weight: Font.DemiBold
            MouseArea {
                id: doneArea
                anchors.fill: parent
                anchors.margins: -8
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closeRequested()
            }
        }

        Rectangle {
            id: providers
            anchors.right: parent.right
            width: 3 * segmentWidth + 4
            height: 32
            radius: Theme.r(10)
            color: M3.a(M3.surfaceText, 0.08)
            readonly property int segmentWidth: 94
            readonly property int current: Math.max(0, root.providerList.findIndex(x => x.name === root.provider))

            Rectangle {
                x: 2 + providers.current * providers.segmentWidth
                y: 2
                width: providers.segmentWidth
                height: parent.height - 4
                radius: Theme.r(8)
                color: M3.a(M3.surfaceText, 0.16)
                border.width: 1
                border.color: M3.a(M3.surfaceText, 0.08)
                Behavior on x { NumberAnimation { duration: Motion.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.decel } }
            }
            Row {
                x: 2
                Repeater {
                    model: root.providerList
                    delegate: Item {
                        id: seg
                        required property var modelData
                        required property int index
                        width: providers.segmentWidth
                        height: providers.height
                        Text {
                            anchors.centerIn: parent
                            text: seg.modelData.label
                            color: M3.surfaceText
                            font.family: M3.font
                            font.pixelSize: M3.microSize
                            font.weight: providers.current === seg.index ? Font.DemiBold : Font.Normal
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.provider = seg.modelData.name
                                root.providerSelected(seg.modelData.name)
                                if (root.searchText.trim() !== "") root.search(root.searchText)
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- page ----
    G2ClipRect {
        anchors { top: header.bottom; bottom: toolbar.top; left: parent.left; right: parent.right
                  topMargin: M3.space3; bottomMargin: M3.space2 }
        radius: Theme.r(22)
        smoothing: 0.6
        color: M3.a(M3.surfaceText, 0.05)

        WebEngineView {
            id: page
            property bool painted: false      // hide the blank page until there is something to show
            anchors.fill: parent
            profile: compactProfile
            backgroundColor: dark ? "#1c1c1e" : "white"
            // follow the shell theme: dark when its surface colour is dark
            readonly property bool dark: Surface.dark
            function applyScheme() {
                if ("forceDarkMode" in settings) settings.forceDarkMode = dark
                else console.warn("Web preview dark mode needs Qt 6.7 or newer")
            }
            Component.onCompleted: applyScheme()
            onDarkChanged: applyScheme()
            opacity: painted ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.ms(260) } }
            onUrlChanged: root.addressText = String(url)
            onLoadProgressChanged: if (loadProgress >= 70) painted = true
            onLoadingChanged: info => { if (info.status !== WebEngineView.LoadStartedStatus) painted = true }
        }
    }

    // ---- bottom: back, forward, address capsule, open ----
    Item {
        id: toolbar
        anchors.bottom: parent.bottom
        width: parent.width
        height: 40

        Row {
            id: leading
            BarButton { icon: "ui/back"; onClicked: root.goBack() }
            BarButton { icon: "ui/forward"; enabled: page.canGoForward; onClicked: page.goForward() }
        }
        BarButton {
            id: external
            anchors.right: parent.right
            icon: "ui/external"
            onClicked: root.openInBrowser()
        }

        Rectangle {
            id: capsule
            x: leading.width + M3.space1
            width: toolbar.width - leading.width - external.width - M3.space1 * 2
            height: parent.height
            radius: Theme.r(13)
            color: M3.a(M3.surfaceText, addressInput.activeFocus ? 0.13 : 0.08)
            clip: true
            Behavior on color { ColorAnimation { duration: Motion.ms(160) } }

            Text {
                anchors.centerIn: parent
                width: parent.width - 80
                visible: !addressInput.activeFocus
                horizontalAlignment: Text.AlignHCenter
                text: root.hostOf(root.addressText)
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: M3.surfaceText
                font.family: M3.font
                font.pixelSize: M3.bodySmallSize
            }
            TextInput {
                id: addressInput
                anchors { fill: parent; leftMargin: 14; rightMargin: 40 }
                verticalAlignment: TextInput.AlignVCenter
                opacity: activeFocus ? 1 : 0
                clip: true
                selectByMouse: true
                color: M3.surfaceText
                selectedTextColor: M3.primaryContainerText
                selectionColor: M3.primaryContainer
                font.family: M3.font
                font.pixelSize: M3.bodySmallSize
                onAccepted: { root.navigate(text); root.focusPage() }
            }
            MouseArea {
                anchors.fill: addressInput
                visible: !addressInput.activeFocus
                cursorShape: Qt.IBeamCursor
                onClicked: {
                    addressInput.text = root.addressText
                    addressInput.forceActiveFocus()
                    addressInput.selectAll()
                }
            }
            BarButton {
                anchors.right: parent.right
                tint: M3.surfaceText
                icon: page.loading ? "ui/close" : "ui/reload"
                onClicked: { if (page.loading) page.stop(); else page.reload() }
            }
            // Safari's loading line, along the bottom of the address capsule
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width * page.loadProgress / 100
                height: 2
                color: M3.primary
                opacity: page.loading ? 1 : 0
                Behavior on width { enabled: page.loading; NumberAnimation { duration: Motion.ms(160) } }
                Behavior on opacity { NumberAnimation { duration: Motion.ms(260) } }
            }
        }
    }
}
