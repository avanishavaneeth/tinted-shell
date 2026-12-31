#!/usr/bin/env python3
"""NetworkManager / BlueZ backend for ConnectionPanel.qml.

  status wifi [no|auto|yes]     list networks ("no" answers instantly from the cache)
  status bluetooth              list devices (never scans, so it is quick)
  discover                      scan for nearby Bluetooth devices for a few seconds
  radio wifi|bluetooth on|off
  act                           one JSON line on stdin: {kind, verb, key, password, value}

Stream safety: nothing printed here ever contains an IP, MAC, BSSID, UUID or raw tool
output. Failures are short codes, Bluetooth devices are addressed by an opaque key, and
passwords and network names arrive on stdin, not on this script's command line.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

ENV = dict(os.environ, LC_ALL="C.UTF-8", LANGUAGE="C")
MAC = re.compile(r"(?:[0-9A-Fa-f]{2}[:_-]){5}[0-9A-Fa-f]{2}")
ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]|[\x01\x02\r]")


class Fail(Exception):
    def __init__(self, code):
        super().__init__(code)
        self.code = code


def run(args, *, timeout=10, input_text=None):
    return subprocess.run(args, text=True, errors="replace", input=input_text, env=ENV,
                          capture_output=True, timeout=timeout, check=False)


def split_terse(line):
    """Split one `nmcli -t --escape yes` line."""
    fields, part, escaped = [], "", False
    for ch in line:
        if escaped:
            part, escaped = part + ch, False
        elif ch == "\\":
            escaped = True
        elif ch == ":":
            fields.append(part)
            part = ""
        else:
            part += ch
    fields.append(part)
    return fields


# ───────────────────────────── Wi-Fi ─────────────────────────────

def nm(*args, **kw):
    return run(["nmcli", *args], **kw)


def profiles():
    """Saved Wi-Fi profiles, newest first: [{uuid, ssid, auto, active}]."""
    p = nm("-t", "--escape", "yes", "-f", "NAME,UUID,TYPE,AUTOCONNECT,TIMESTAMP,ACTIVE",
           "connection", "show")
    found = []
    for line in p.stdout.splitlines():
        f = split_terse(line)
        if len(f) >= 6 and f[2] == "802-11-wireless":
            found.append({"uuid": f[1], "ssid": f[0], "auto": f[3] == "yes",
                          "used": int(f[4] or 0) if f[4].isdigit() else 0, "active": f[5] == "yes"})
    if found:
        # A profile's name is not always the network name, so ask for the real SSIDs in one call.
        args = ["-t", "--escape", "no", "-f", "connection.uuid,802-11-wireless.ssid", "connection", "show"]
        for item in found:
            args += ["uuid", item["uuid"]]
        ssids, current = {}, None
        for line in nm(*args).stdout.splitlines():
            key, _, value = line.partition(":")
            if key == "connection.uuid":
                current = value
            elif key == "802-11-wireless.ssid" and current and value:
                ssids[current] = value
        for item in found:
            item["ssid"] = ssids.get(item["uuid"], item["ssid"])
    return sorted(found, key=lambda x: (not x["active"], -x["used"]))


def wifi_status(rescan="auto"):
    if nm("radio", "wifi").stdout.strip() == "disabled":
        return {"radio": False, "available": True, "items": []}
    devices = nm("-t", "-f", "TYPE", "device").stdout.split()
    if "wifi" not in devices:
        return {"radio": True, "available": False, "items": []}
    cmd = ["-t", "--escape", "yes", "-f", "IN-USE,SSID,SIGNAL,SECURITY,FREQ",
           "device", "wifi", "list", "--rescan"]
    p = nm(*cmd, rescan, timeout=25)
    if p.returncode and rescan != "no":   # "scanning not allowed immediately": use the cache
        p = nm(*cmd, "no")
    if p.returncode:
        raise Fail("failed")
    saved = {}
    for item in profiles():
        saved.setdefault(item["ssid"], item)
    best = {}
    for line in p.stdout.splitlines():
        f = split_terse(line)
        if len(f) < 5 or not f[1]:
            continue
        active, ssid, strength, security, freq = f[:5]
        level = max(0, min(100, int(strength))) if strength.isdigit() else 0
        mhz = int(freq.split()[0]) if freq.split() and freq.split()[0].isdigit() else 0
        profile = saved.get(ssid)
        row = {
            "key": ssid, "name": ssid, "level": level,
            "secure": any(t in security for t in ("WPA", "WEP", "802.1X")),
            "enterprise": "802.1X" in security, "wep": "WEP" in security,
            "band": "6G" if mhz >= 5925 else "5G" if mhz >= 4900 else "2.4G" if mhz else "",
            "known": profile is not None, "connected": active == "*",
            "autoconnect": bool(profile and profile["auto"]),
        }
        old = best.get(ssid)   # one row per network, not one per access point
        if not old or (row["connected"], level) > (old["connected"], old["level"]):
            best[ssid] = row
    items = sorted(best.values(),
                   key=lambda x: (not x["connected"], not x["known"], -x["level"], x["name"].lower()))
    return {"radio": True, "available": True, "items": items}


def wifi_error(proc, had_password):
    text = (proc.stderr + " " + proc.stdout).lower()
    if "secrets were required" in text or "no secrets" in text or "802-11-wireless-security" in text:
        return "wrong-password" if had_password else "need-password"
    if "not authorized" in text or "insufficient privileges" in text:
        return "denied"
    if "no network with ssid" in text:
        return "not-found"
    if "timeout" in text:
        return "timeout"
    return "failed"


def wifi_connect(ssid, password):
    before = profiles()
    mine = [p for p in before if p["ssid"] == ssid]
    previous = next((p["uuid"] for p in before if p["active"] and p["ssid"] != ssid), None)

    if mine and not password:
        result = nm("--wait", "25", "connection", "up", "uuid", mine[0]["uuid"], timeout=35)
    elif password:
        # The panel only asks for a saved network's password after the stored one failed.
        for item in mine:
            nm("connection", "delete", "uuid", item["uuid"])
        # --ask reads the password from stdin, so it never appears in the process list.
        result = nm("--wait", "25", "--ask", "device", "wifi", "connect", ssid,
                    timeout=35, input_text=password + "\n")
    else:
        result = nm("--wait", "25", "device", "wifi", "connect", ssid, timeout=35)

    if not result.returncode:
        return
    code = wifi_error(result, bool(password))
    old = {p["uuid"] for p in before}
    for item in profiles():                      # drop the half-made profile
        if item["ssid"] == ssid and item["uuid"] not in old:
            nm("connection", "delete", "uuid", item["uuid"])
    if previous:                                 # put the person back where they were
        try:
            nm("--wait", "15", "connection", "up", "uuid", previous, timeout=20)
        except subprocess.TimeoutExpired:
            pass
    raise Fail(code)


def wifi_act(verb, ssid, password, value):
    if verb == "connect":
        return wifi_connect(ssid, password)
    mine = [p for p in profiles() if p["ssid"] == ssid]
    if verb == "disconnect":
        targets = [p for p in mine if p["active"]]
        commands = [("--wait", "15", "connection", "down", "uuid", p["uuid"]) for p in targets]
    elif verb == "forget":
        commands = [("connection", "delete", "uuid", p["uuid"]) for p in mine]
    elif verb == "autoconnect":
        commands = [("connection", "modify", "uuid", p["uuid"], "connection.autoconnect",
                     "yes" if value else "no") for p in mine]
    else:
        raise Fail("failed")
    if not commands:
        raise Fail("not-found")
    for command in commands:
        if nm(*command, timeout=20).returncode:
            raise Fail("failed")


# ─────────────────────────── Bluetooth ───────────────────────────

def bt(*args, **kw):
    p = run(["bluetoothctl", *args], **kw)
    p.stdout = ANSI.sub("", p.stdout)
    return p


def bt_key(mac):
    return hashlib.sha256(mac.upper().encode()).hexdigest()[:16]


def bt_macs():
    found = {}
    for line in bt("devices").stdout.splitlines():
        m = re.match(r"\s*Device\s+(" + MAC.pattern + r")\s*(.*)", line)
        if m:
            found[m.group(1)] = m.group(2)
    return found


def bt_info(mac):
    info = {}
    for line in bt("info", mac).stdout.splitlines():
        key, sep, value = line.strip().partition(": ")
        if sep:
            info.setdefault(key, value)
    return info


def bt_row(entry):
    mac, listed = entry
    info = bt_info(mac)
    paired = info.get("Paired") == "yes"
    name = (info.get("Alias") or info.get("Name") or listed).strip()
    if not name or MAC.search(name):     # unnamed devices are reported as their address
        if not paired:
            return None
        name = "Unnamed device"
    battery = re.search(r"\((\d+)\)", info.get("Battery Percentage", ""))
    return {
        "key": bt_key(mac), "name": name, "icon": info.get("Icon", ""),
        "connected": info.get("Connected") == "yes", "known": paired,
        "autoconnect": info.get("Trusted") == "yes",
        "battery": int(battery.group(1)) if battery else -1,
    }


def bt_status():
    show = bt("show").stdout
    if "Controller" not in show:
        return {"radio": False, "available": False, "items": []}
    if "Powered: yes" not in show:
        return {"radio": False, "available": True, "items": []}
    entries = list(bt_macs().items())[:40]
    with ThreadPoolExecutor(max_workers=8) as pool:
        items = [row for row in pool.map(bt_row, entries) if row]
    items.sort(key=lambda x: (not x["connected"], not x["known"], x["name"].lower()))
    return {"radio": True, "available": True, "items": items}


def bt_discover():
    try:
        bt("--timeout", "10", "scan", "on", timeout=15)
    except subprocess.TimeoutExpired:
        pass


def bt_error(text):
    text = text.lower()
    if "authentication" in text:
        return "pair-failed"
    if "page timeout" in text or "host is down" in text or "not available" in text:
        return "not-found"
    if "profile-unavailable" in text:
        return "unsupported"
    return "failed"


def bt_act(verb, key, value):
    mac = next((m for m in bt_macs() if bt_key(m) == key), None)
    if not mac:
        raise Fail("not-found")
    if verb == "connect":
        log = ""
        if bt_info(mac).get("Paired") != "yes":
            try:
                p = bt("--agent", "NoInputNoOutput", "pair", mac, timeout=30)
                log = p.stdout + p.stderr
            except subprocess.TimeoutExpired:
                log = "page timeout"
            bt("trust", mac)
        p = bt("connect", mac, timeout=25)
        if bt_info(mac).get("Connected") != "yes":   # old bluetoothctl exits 0 even on failure
            raise Fail(bt_error(p.stdout + p.stderr + log))
        return
    command = {"disconnect": "disconnect", "forget": "remove",
               "autoconnect": "trust" if value else "untrust"}.get(verb)
    if not command:
        raise Fail("failed")
    p = bt(command, mac, timeout=20)
    if p.returncode:
        raise Fail(bt_error(p.stdout + p.stderr))


# ───────────────────────────── entry ─────────────────────────────

def set_radio(kind, state):
    if state not in ("on", "off"):
        raise Fail("failed")
    if kind == "wifi":
        if nm("radio", "wifi", state).returncode:
            raise Fail("denied")
        return
    p = bt("power", state)
    if state == "on" and (p.returncode or "failed" in (p.stdout + p.stderr).lower()):
        try:                                   # soft-blocked adapter (airplane mode)
            run(["rfkill", "unblock", "bluetooth"])
        except FileNotFoundError:
            pass
        p = bt("power", state)
    if p.returncode:
        raise Fail("failed")


def main(argv):
    cmd = argv[0] if argv else ""
    if cmd == "status" and len(argv) >= 2 and argv[1] == "wifi":
        rescan = argv[2] if len(argv) > 2 and argv[2] in ("no", "auto", "yes") else "auto"
        return wifi_status(rescan)
    if cmd == "status" and argv[1:] == ["bluetooth"]:
        return bt_status()
    if cmd == "discover":
        bt_discover()
        return {}
    if cmd == "radio" and len(argv) == 3:
        set_radio(argv[1], argv[2])
        return {}
    if cmd == "act":
        req = json.loads(sys.stdin.readline())
        verb, key = str(req["verb"]), str(req["key"])
        value = bool(req.get("value"))
        if req.get("kind") == "wifi":
            wifi_act(verb, key, str(req.get("password") or ""), value)
        else:
            bt_act(verb, key, value)
        return {}
    raise Fail("failed")


if __name__ == "__main__":
    try:
        out = {"ok": True, **main(sys.argv[1:])}
    except Fail as exc:
        out = {"ok": False, "code": exc.code}
    except FileNotFoundError:
        out = {"ok": False, "code": "missing-tool"}
    except subprocess.TimeoutExpired:
        out = {"ok": False, "code": "timeout"}
    except Exception:          # never echo exception text: it can hold names or addresses
        out = {"ok": False, "code": "failed"}
    print(json.dumps(out, ensure_ascii=False))
    sys.exit(0 if out["ok"] else 1)
