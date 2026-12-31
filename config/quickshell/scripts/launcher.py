#!/usr/bin/env python3
"""Search backend for Launcher.qml. Prints a JSON list of {name, desc, kind, arg}."""
import json, os, re, shutil, subprocess, sys, time, unicodedata
import urllib.parse

HOME = os.path.expanduser("~")


def item(name, desc, kind, arg):
    return {"name": name, "desc": desc, "kind": kind, "arg": arg}


def files(q):
    q, out, end = q.lower(), [], time.time() + 1.5
    if len(q) < 2:
        return [item("Type at least 2 letters", "Searches file names in your home folder", "none", "")]
    for root, dirs, names in os.walk(HOME):
        dirs[:] = [d for d in dirs if not d.startswith(".") and d not in ("node_modules", "__pycache__")]
        for n in dirs + names:
            if q in n.lower() and not n.startswith("."):
                p = os.path.join(root, n)
                out.append(item(n, "~" + root[len(HOME):], "open", p))
        if len(out) >= 40 or time.time() > end:
            break
    return out[:40]


def commands(q):
    out = [item(q, "Run this command", "run", q)] if q.strip() else []
    seen = set()
    word = q.split()[0].lower() if q.split() else ""
    for d in os.environ.get("PATH", "").split(os.pathsep):
        try:
            for n in os.listdir(d):
                if word and n.startswith(word) and n not in seen:
                    seen.add(n)
        except OSError:
            pass
    return out + [item(n, "Command", "run", n) for n in sorted(seen)[:30]]


def emoji(q):
    words, out = q.lower().split(), []
    for lo, hi in ((0x1F600, 0x1F64F), (0x1F300, 0x1F5FF), (0x1F900, 0x1F9FF), (0x1F680, 0x1F6FF),
                   (0x1FA70, 0x1FAFF), (0x2600, 0x27BF)):
        for c in range(lo, hi + 1):
            name = unicodedata.name(chr(c), "").lower()
            if name and all(w in name for w in words):
                out.append(item(chr(c) + "  " + name, "Enter copies it", "copy", chr(c)))
                if len(out) >= 60:
                    return out
    return out


def clipboard(q):
    helper = os.path.join(os.path.dirname(os.path.abspath(__file__)), "clip-helper.py")
    p = subprocess.run([sys.executable, helper, "list"], capture_output=True, text=True, timeout=15)
    data = json.loads(p.stdout)
    if not data.get("ok"):
        return [item("Clipboard history unavailable", str(data.get("error", ""))[:80], "none", "")]
    out = []
    for it in data["items"]:
        text = " ".join(str(it.get("text") or it.get("name") or "Image").split())
        if q.lower() in text.lower():
            out.append(item(text[:80], "Image" if it.get("kind") == "image" else "Text", "clip", str(it["id"])))
    return out[:40]


def web(q):
    """Return a browser action; web pages are opened outside Quickshell."""
    q = q.strip()
    if not q:
        return []
    browser = "https://duckduckgo.com/?q=" + urllib.parse.quote_plus(q)
    return [item("Search DuckDuckGo in your browser", "Opens in your default browser", "open", browser)]


def run_json(cmd):
    return json.loads(subprocess.run(cmd, capture_output=True, text=True, timeout=5).stdout)


def window_list():
    if os.environ.get("NIRI_SOCKET"):
        return [(w.get("title"), w.get("app_id"), ["niri", "msg", "action", "focus-window", "--id", str(w["id"])])
                for w in run_json(["niri", "msg", "--json", "windows"])]
    if os.environ.get("SWAYSOCK"):
        found, stack = [], [run_json(["swaymsg", "-t", "get_tree"])]
        while stack:
            n = stack.pop()
            stack += n.get("nodes", []) + n.get("floating_nodes", [])
            if n.get("pid"):
                app = n.get("app_id") or (n.get("window_properties") or {}).get("class")
                found.append((n.get("name"), app, ["swaymsg", "[con_id=%d]" % n["id"], "focus"]))
        return found
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return [(w.get("title"), w.get("class"), ["hyprctl", "dispatch", "focuswindow", "address:" + w["address"]])
                for w in run_json(["hyprctl", "clients", "-j"])]
    return []


def windows(q):
    return [item(t or a or "Window", a or "", "exec", cmd) for t, a, cmd in window_list()
            if q.lower() in ((t or "") + " " + (a or "")).lower()]


def tools(q):
    ipc = lambda *a: ["qs", "ipc", "call", *a]
    all_tools = [
        ("Screenshot area", ipc("screenshot", "region")), ("Screenshot screen", ipc("screenshot", "fullscreen")),
        ("Voice note", ipc("recorder", "toggle")), ("Caffeine", ipc("caffeine", "toggle")),
        ("Notifications", ipc("notifications", "open")), ("Clipboard panel", ipc("clipboard", "open")),
        ("Lock screen", ipc("lock", "lock")),
    ]
    return [item(n, "Tool", "exec", c) for n, c in all_tools if q.lower() in n.lower()]


def snippets(q):
    path = os.path.join(HOME, ".config", "quickshell-snippets.json")
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except FileNotFoundError:
        return [item("No snippets yet", 'Create ~/.config/quickshell-snippets.json: {"name": "text"}', "none", "")]
    except ValueError:
        return [item("Snippets file is not valid JSON", "~/.config/quickshell-snippets.json", "none", "")]
    return [item(k, " ".join(v.split())[:80], "copy", v) for k, v in data.items() if q.lower() in (k + v).lower()]


def packages(q):
    if len(q.strip()) < 2 or not shutil.which("dnf"):
        return [item("Type a package name", "Searches Fedora packages with dnf", "none", "")]
    p = subprocess.run(["dnf", "-q", "repoquery", "--latest-limit=1", "--qf", "%{name}\t%{summary}\n",
                        "*%s*" % q.strip()], capture_output=True, text=True, timeout=30)
    seen = {}
    for line in p.stdout.splitlines():
        name, _, summary = line.partition("\t")
        if name:
            seen.setdefault(name, summary)
    names = sorted(seen, key=lambda n: (n != q, not n.startswith(q), len(n)))[:30]
    return [item(n, seen[n] + "  (Enter copies install command)", "copy", "sudo dnf install " + n) for n in names]


if __name__ == "__main__":
    mode, query = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else ""
    try:
        result = {"files": files, "commands": commands, "emoji": emoji, "clipboard": clipboard, "windows": windows,
                  "tools": tools, "snippets": snippets, "packages": packages, "web": web}[mode](query)
    except Exception as err:
        result = [item("Search failed", str(err).replace(HOME, "~")[:100], "none", "")]
    print(json.dumps(result))
