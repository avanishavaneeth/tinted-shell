#!/usr/bin/env python3
"""Keeps boot.json: boot count, whether setup is done, and the battery answer.

    boot-state.py                       count this boot, print the state
    boot-state.py done [battery=yes|no] mark setup as finished, save the confirmed answer

The first boot is only recorded. Setup is shown from the second boot until it is finished.
"""
import json, os, sys
from pathlib import Path

SETUP_BOOT = 2


def has_battery(root=Path("/sys/class/power_supply")):
    """True if the kernel lists a battery that powers this machine (not a mouse or headset)."""
    def read(p):
        try:
            return p.read_text().strip()
        except OSError:
            return ""
    return any(read(d / "type") == "Battery" and read(d / "scope") != "Device"
               for d in root.glob("*"))


folder = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "tinted"
path = folder / "boot.json"
try:
    state = json.loads(path.read_text())
    assert isinstance(state, dict)
except (OSError, ValueError, AssertionError):
    state = {"boots": 0, "setupDone": (folder / "setup-done").exists()}

try:
    boot_id = Path("/proc/sys/kernel/random/boot_id").read_text().strip()
except OSError:
    boot_id = ""
if state.get("bootId") != boot_id:      # reloading Quickshell is not a new boot
    state["boots"] = state.get("boots", 0) + 1
    state["bootId"] = boot_id
if "done" in sys.argv[1:]:
    state["setupDone"] = True
state["batteryDetected"] = has_battery()          # checked again on every run
for arg in sys.argv[1:]:
    if arg in ("battery=yes", "battery=no"):
        state["batteryConfirmed"] = arg == "battery=yes"
state["showSetup"] = state["boots"] >= SETUP_BOOT and not state.get("setupDone", False)

folder.mkdir(parents=True, exist_ok=True)
tmp = path.with_suffix(".tmp")
tmp.write_text(json.dumps(state, indent=2) + "\n")
tmp.replace(path)
print(json.dumps(state))
