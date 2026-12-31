pragma Singleton
// Picks the distro logo from /etc/os-release; Settings > Bar > Logo can override it.
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root
    property string detected: "linux"      // Tux when the OS is unknown
    // Every assets/icons/logo-*.svg file becomes an available logo choice.
    property var choices: ["archlinux", "debian", "ubuntu", "fedora", "nixos", "gentoo", "opensuse",
                           "redhat", "artixlinux", "kalilinux", "linux", "custom"]
    // "auto", or a saved choice that no longer exists, means the detected logo
    readonly property string logo: choices.indexOf(BarSettings.logo) >= 0 ? BarSettings.logo : detected
    onLogoChanged: Quickshell.execDetached(["cp", Quickshell.shellDir + "/assets/icons/logo-" + logo + ".svg",
                                           Quickshell.shellDir + "/assets/icons/distro.svg"])

    // Copies an SVG into assets/icons as logo-<file name>.svg and selects it.
    property string adding: ""
    function add(path) {
        let p = String(path).trim().replace(/^file:\/\//, "").replace(/^['"]|['"]$/g, "")
        if (p.startsWith("~/")) p = Quickshell.env("HOME") + p.slice(1)
        const name = p.split("/").pop().replace(/\.svg$/i, "").toLowerCase().replace(/[^a-z0-9_-]+/g, "-")
        if (!/\.svg$/i.test(p) || name === "" || copy.running) return
        adding = name
        // an SVG with no fill colour would be black, so give it a white one
        copy.command = ["sh", "-c", 'sed "/<svg[^>]*fill=/!s/<svg /<svg fill=\\"#ffffff\\" /" "$1" > "$2.tmp" && mv "$2.tmp" "$2" || { rm -f "$2.tmp"; exit 1; }',
                        "sh", p, Quickshell.shellDir + "/assets/icons/logo-" + name + ".svg"]
        copy.running = true
    }
    Process {
        id: copy
        onExited: code => {
            if (code !== 0) return
            scanLogos.running = true
            if (root.choices.indexOf(root.adding) < 0) root.choices = root.choices.concat([root.adding])
            BarSettings.set("logo", root.adding)
        }
    }

    function pick(t) {
        const get = k => { const m = t.match(new RegExp("^" + k + "=[\"']?([^\"'\\n]*)", "m")); return m ? m[1].toLowerCase() : "" }
        const names = { arch: "archlinux", archlinux: "archlinux", debian: "debian", ubuntu: "ubuntu",
                        fedora: "fedora", nixos: "nixos", gentoo: "gentoo", opensuse: "opensuse", suse: "opensuse",
                        "opensuse-tumbleweed": "opensuse", "opensuse-leap": "opensuse",
                        artix: "artixlinux", kali: "kalilinux" }
        const own = get("ID")
        if (own === "rhel") return "redhat"       // RHEL itself; its rebuilds show Fedora
        const id = [own].concat(get("ID_LIKE").split(" ")).find(i => names[i])
        return id ? names[id] : "linux"
    }

    FileView { path: "/etc/os-release"; blockLoading: true; onLoaded: root.detected = root.pick(text()) }

    // Discover user-added SVG logos automatically. Name files logo-<name>.svg.
    Process {
        id: scanLogos
        command: ["find", Quickshell.shellDir + "/assets/icons", "-maxdepth", "1", "-type", "f", "-name", "logo-*.svg", "-printf", "%f\n"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = text.split("\n").map(f => f.trim())
                    .filter(f => f.startsWith("logo-") && f.endsWith(".svg"))
                    .map(f => f.slice(5, -4)).filter(f => f.length > 0)
                if (found.length > 0) root.choices = Array.from(new Set(found)).sort()
            }
        }
        Component.onCompleted: running = true
    }
}
