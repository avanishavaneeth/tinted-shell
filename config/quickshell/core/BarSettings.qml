// BarSettings.qml - persisted bar configuration (bar.json).
//
// Two independent bar styles share one file:
//   Spacious (style "full")    top / bottom / left / right, scales wsScale .. batScale
//   Compact  (style "island")  top / bottom only,          scales cWsScale .. cBatScale
// Each style keeps its own edge and its own widget sizes, so switching between them never
// disturbs the other layout. Do Not Disturb, Focus and the saved Compact style all use
// the Compact bar; its edge is clamped to top/bottom on load (core/BarPosition.js).
pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "../core/BarPosition.js" as BP
import "../core"
import "../components"
import "../bar"
import "../panels"
import "../focus"
import "../widgets"
import "../stage"
import "../lock"

Singleton {
    id: root
    readonly property alias enabled: a.enabled
    readonly property string position: "top"               // Spacious: top | bottom | left | right
    readonly property string compactPosition: "top" // Compact: top | bottom
    readonly property string style: "island"                     // full | island
    readonly property alias spaciousNoCuts: a.spaciousNoCuts   // Spacious only: one continuous surface
    readonly property alias logo: a.logo
    readonly property alias logoAsked: a.logoAsked
    readonly property alias workspaceStyle: a.workspaceStyle
    readonly property alias barDesign: a.barDesign             // Spacious only, see bar/Bar.qml
    // Independent per-widget scales (0.7 .. 1.5, 1.0 = default) for the Spacious bar.
    readonly property alias wsScale: a.wsScale           // workspace indicators
    readonly property alias archScale: a.archScale       // Fedora logo
    readonly property alias clockScale: a.clockScale     // clock / time text
    readonly property alias weatherScale: a.weatherScale // weather icon + temperature
    readonly property alias obsScale: a.obsScale         // OBS indicator text
    readonly property alias iconScale: a.iconScale       // tray / quick icons
    readonly property alias menuScale: a.menuScale       // layout indicator + layout popup
    readonly property alias batScale: a.batScale         // battery indicator icon / percentage
    // The same scales for the Compact bar.
    readonly property alias compactWsScale: a.cWsScale
    readonly property alias compactArchScale: a.cArchScale
    readonly property alias compactClockScale: a.cClockScale
    readonly property alias compactWeatherScale: a.cWeatherScale
    readonly property alias compactObsScale: a.cObsScale
    readonly property alias compactIconScale: a.cIconScale
    readonly property alias compactMenuScale: a.cMenuScale
    readonly property alias compactBatScale: a.cBatScale
    readonly property string slideEdge: root.activePosition === "bottom" ? "bottom" : "top"
    readonly property alias slide: a.slide         // Slide: panels attach to an edge and slide out of it
    readonly property alias searchMenu: a.searchMenu   // Search menu instead of Rofi outside Focus mode
    readonly property alias obsEnabled: a.obsEnabled
    readonly property alias glass: a.glass         // refracting glass surfaces
    readonly property alias glassWindows: a.glassWindows   // the same glass behind app windows
    readonly property alias glassStyle: a.glassStyle       // liquid | normal | water
    readonly property alias blur: a.blur           // master: allow frosted look
    readonly property alias speed: a.speed             // global animation speed, 0.5 .. 3 (higher = faster)
    readonly property alias panelSpeed: a.panelSpeed   // extra multiplier: panels, drawers, menus
    readonly property alias barSpeed: a.barSpeed       // extra multiplier: the bar
    readonly property alias widgetSpeed: a.widgetSpeed // extra multiplier: desktop widgets
    // Compatibility alias: the saved preference now lives in preferences.json.
    readonly property bool clock24h: Preferences.clock24h
    // Shared shell look tokens; blur is rendered by Hyprland layer rules.
    // Glass draws its own rim; a drop shadow under see-through glass shows up as a blurred halo.
    readonly property bool glassLook: a.glass && !Preferences.solid
    readonly property bool shadows: a.shadows && !glassLook
    readonly property alias savedShadows: a.shadows       // what the Settings switch shows
    readonly property alias transparent: a.transparent
    readonly property alias shadowSize: a.shadowSize       // 0..1  MultiEffect shadowBlur
    readonly property alias shadowLength: a.shadowLength   // 0..24 px vertical offset
    readonly property alias shadowOpacity: a.shadowOpacity // shared soft shadow opacity
    // Solid panels = not transparent
    readonly property bool opaque: !a.transparent

    // Do not restart the compositor blur rule for unrelated bar.json reloads
    // (for example when another preference is saved). The user's saved blur
    // choice is applied once at startup and again only when that choice changes.
    property bool effectsInitialized: false
    property bool lastAppliedBlur: false

    // One surface opacity for every translucent panel (0..100% -> 0..1 fill alpha).
    // Glass needs a thin tint to be seen through, whatever the Transparency switch says. The
    // opacity slider still works (0.18 .. 0.34); 0.18 keeps it above the plugin's mask (0.12).
    // water is clearer still (0.16 stays above the plugin's mask)
    readonly property real panelAlpha: glassLook && a.glassStyle === "water" ? Math.max(0.16, Preferences.opacityAlpha * 0.22)
        : glassLook ? Math.max(0.18, Preferences.opacityAlpha * 0.34)
        : !a.transparent ? 1.0 : Preferences.variantAlpha

    // Which bar is actually on screen right now.
    //   compact  Compact style, Do Not Disturb or Focus
    //   spacious Spacious style in normal use
    readonly property bool compact: true
    // The edge the bar is on right now. Compact can only ever be top or bottom.
    readonly property string activePosition: "top"
    readonly property string activeStyleLabel: root.compact ? "Compact" : "Spacious"
    // Legal positions for the style being shown (used by Settings > Bar).
    readonly property var positionOptions: root.compact ? BP.COMPACT : BP.FULL

    function setClock24h(v) { Preferences.setClock24h(v) }
    function setPanelOpacity(v) { Preferences.setPanelOpacity(v) }

    // Change the position of the bar that is currently shown; the other style's edge stays put.
    function setPosition(v) {
        if (root.compact) {
            const e = BP.compactEdge(v)
            if (a.compactPosition !== e) { a.compactPosition = e; file.writeAdapter() }
        } else {
            if (a.position !== v) { a.position = v; file.writeAdapter() }
        }
    }

    // Keybinding / IPC entry point: step the bar that is on screen to its next legal edge.
    // Compact flips top <-> bottom; Spacious walks top -> right -> bottom -> left -> top.
    // Never sends the Compact bar to a side edge (core/BarPosition.js).
    function cyclePosition() {}   // the bar is always on top

    // Repairs bar.json after it is loaded: missing/invalid positions are corrected and
    // written back once, so a bad saved value can never leave the Compact bar on a side edge.
    function _sanitize() {
        if (["liquid", "rings", "numbers"].indexOf(a.workspaceStyle) < 0) { a.workspaceStyle = "rings"; file.writeAdapter() }
        const r = BP.sanitize(String(file.text() || ""), String(a.position || ""),
                              String(a.compactPosition || ""), String(a.position || ""))
        if (a.position !== r.full) a.position = r.full
        if (a.compactPosition !== r.compact) a.compactPosition = r.compact
        if (r.changed) file.writeAdapter()
    }

    function set(key, value) {
        if (key === "clock24h") { Preferences.setClock24h(value); return }
        if (key === "panelOpacity") { Preferences.setPanelOpacity(value); return }
        if (key === "reducedMotion") { Preferences.set(key, value); return }
        if (key === "position") { root.setPosition(value); return }
        if (key === "compactPosition") { a.compactPosition = BP.compactEdge(value); file.writeAdapter(); return }
        if (key === "opaque") {
            a.transparent = !value
        } else {
            a[key] = value
        }
        file.writeAdapter()
        if (key === "blur") root.applyEffects()
    }

    function applyEffects() {
        const desired = !!a.blur
        if (root.effectsInitialized && root.lastAppliedBlur === desired) return
        // Record before launching the helper so a fast FileView reload cannot
        // issue a duplicate rule update while writeAdapter() is settling.
        root.effectsInitialized = true
        root.lastAppliedBlur = desired
        Quickshell.execDetached(["bash", Quickshell.shellDir + "/scripts/apply-shell-effects.sh", "blur", desired ? "on" : "off"])
    }

    FileView {
        id: file
        path: Quickshell.shellDir + "/bar.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { root._sanitize(); root.applyEffects() }
        onLoadFailed: { writeAdapter(); root.applyEffects() }
        JsonAdapter {
            id: a
            property bool enabled: true
            property string position: "top"           // Spacious: top | bottom | left | right
            property string compactPosition: "top"    // Compact: top | bottom
            property string style: "full"             // full | island
            property bool spaciousNoCuts: false       // false = separate cuts; true = one continuous bar
            property string logo: "auto"
            property bool logoAsked: false
            property string workspaceStyle: "pills"
            property string barDesign: "classic"      // classic | docked | hug | tonal | vibrant | outline | tiles
            property bool obsEnabled: false           // optional OBS Studio activity indicator
            property real wsScale: 1.0
            property real archScale: 1.0
            property real clockScale: 1.0
            property real weatherScale: 1.0
            property real obsScale: 1.0
            property real iconScale: 1.0
            property real menuScale: 1.0
            property real batScale: 1.0
            property real cWsScale: 1.0
            property real cArchScale: 1.0
            property real cClockScale: 1.0
            property real cWeatherScale: 1.0
            property real cObsScale: 1.0
            property real cIconScale: 1.0
            property real cMenuScale: 1.0
            property real cBatScale: 1.0
            property bool slide: true
            property bool searchMenu: false
            property bool blur: true
            property bool glass: false
            property bool glassWindows: false
            property string glassStyle: "liquid"
            property real speed: 1.0
            property real panelSpeed: 1.0
            property real barSpeed: 1.0
            property real widgetSpeed: 1.0
            property bool shadows: true
            property bool transparent: true
            property real shadowSize: 0.85
            property real shadowLength: 10
            property real shadowOpacity: 0.42
        }
    }
}
