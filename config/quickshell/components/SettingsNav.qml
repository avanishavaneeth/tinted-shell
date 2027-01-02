// SettingsNav.qml - arrow-key navigation for a page of settings controls.
// A control takes part by having `kbNav: true`, plus kbActivate() (Enter / Space)
// or kbAdjust(d) (Left / Right). One highlight ring glides to whichever is selected.
import QtQuick
import "../core"

Item {
    id: nav
    property Item area                  // where to look for controls
    property bool active: false         // true while the keyboard is inside the page
    property Item target: null
    property rect spot: Qt.rect(0, 0, 0, 0)

    function collect(item, out) {
        if (!item || !item.visible || !item.enabled) return
        if (item.kbNav === true) { out.push(item); return }
        for (let i = 0; i < item.children.length; i++) collect(item.children[i], out)
    }
    function controls() { const out = []; collect(area, out); return out }
    function box(item) { return item.mapToItem(nav, 0, 0, item.width, item.height) }

    function enter() {
        const list = controls()
        if (!list.length) return
        list.sort((a, b) => { const p = box(a), q = box(b); return (p.y - q.y) || (p.x - q.x) })
        active = true
        select(list[0])
    }
    function leave() { active = false; target = null }

    function select(item) {
        target = item
        reveal(item)
        follow()
    }
    // scroll the page so the selected control is on screen
    function reveal(item) {
        let f = item.parent
        while (f && !(f.contentItem !== undefined && f.contentY !== undefined)) f = f.parent
        if (!f) return
        const r = item.mapToItem(f.contentItem, 0, 0, item.width, item.height)
        const max = Math.max(0, f.contentHeight - f.height)
        let y = f.contentY
        if (r.y - 40 < y) y = r.y - 40
        else if (r.y + r.height + 40 > y + f.height) y = r.y + r.height + 40 - f.height
        y = Math.max(0, Math.min(max, y))
        if (y === f.contentY) return
        scroll.stop(); scroll.target = f; scroll.to = y; scroll.start()
    }
    NumberAnimation { id: scroll; property: "contentY"; duration: Motion.panel(180); easing.type: Easing.OutCubic }

    // Nearest control in the given direction. Returns false when there is none.
    function move(dx, dy) {
        if (!target) return false
        const from = box(target)
        let best = null, bestScore = Infinity
        for (const item of controls()) {
            if (item === target) continue
            const r = box(item)
            const cx = (r.x + r.width / 2) - (from.x + from.width / 2)
            const cy = (r.y + r.height / 2) - (from.y + from.height / 2)
            let score
            if (dy !== 0) {                                   // closest row first, then closest column
                if (cy * dy <= from.height / 2) continue
                score = Math.round(Math.abs(cy) / 16) * 10000 + Math.abs(cx)
            } else {                                          // stay on the same row
                if (cx * dx <= 0 || Math.abs(cy) > Math.max(from.height, r.height) / 2 + 4) continue
                score = Math.abs(cx)
            }
            if (score < bestScore) { best = item; bestScore = score }
        }
        if (best) select(best)
        return !!best
    }
    function adjust(d) {
        if (!target || !target.kbAdjust) return false
        target.kbAdjust(d)
        return true
    }
    function activate() { if (target && target.kbActivate) target.kbActivate() }

    // keep the ring on the control while the page scrolls or lays out again
    function follow() {
        if (!target || !target.parent || !target.visible) {   // control was rebuilt: take the closest one
            let best = null, d = Infinity
            for (const item of controls()) {
                const r = box(item)
                const s = Math.abs(r.x - spot.x) + Math.abs(r.y - spot.y)
                if (s < d) { best = item; d = s }
            }
            if (!best) { leave(); return }
            target = best
        }
        spot = box(target)
    }
    FrameAnimation { running: nav.active && nav.visible; onTriggered: nav.follow() }

    Rectangle {
        visible: nav.active
        x: nav.spot.x - 4; y: nav.spot.y - 4
        width: nav.spot.width + 8; height: nav.spot.height + 8
        radius: Theme.r(14)
        color: "transparent"
        border.width: 2; border.color: M3.primary
        Behavior on x { SmoothedAnimation { duration: Motion.panel(120); velocity: -1 } }
        Behavior on y { SmoothedAnimation { duration: Motion.panel(120); velocity: -1 } }
        Behavior on width { SmoothedAnimation { duration: Motion.panel(120); velocity: -1 } }
        Behavior on height { SmoothedAnimation { duration: Motion.panel(120); velocity: -1 } }
    }
}
