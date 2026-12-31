#!/usr/bin/env python3
"""Report the wallpaper currently displayed by the active Wayland backend.

The picker uses this as the live source of truth when it opens.  The backend
queries are intentionally read-only: they do not set wallpapers, start a
transition, or touch compositor settings.
"""
from __future__ import annotations

import json
import os
from pathlib import Path
import re
import subprocess
import sys
from typing import Callable, Iterable
from urllib.parse import unquote

Run = Callable[[list[str]], subprocess.CompletedProcess[str]]


def run_command(argv: list[str]) -> subprocess.CompletedProcess[str]:
    try:
        return subprocess.run(
            argv,
            check=False,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=1.5,
        )
    except (OSError, subprocess.SubprocessError):
        return subprocess.CompletedProcess(argv, 127, "", "")


def clean_path(value: object) -> str:
    """Normalize a backend image value without changing its file identity."""
    path = str(value or "").strip().strip("\"'")
    if not path or path.lower().startswith(("color:", "solid:", "none")):
        return ""
    if path.startswith("file://"):
        path = unquote(path[7:])
    path = os.path.expanduser(path)
    return path.rstrip("\n\r")


def focused_output_name(run: Run = run_command) -> str:
    """Return the focused Hyprland output name when it can be determined."""
    result = run(["hyprctl", "monitors", "-j"])
    if result.returncode != 0:
        return ""
    try:
        monitors = json.loads(result.stdout)
    except (TypeError, ValueError):
        return ""
    if not isinstance(monitors, list):
        return ""
    for monitor in monitors:
        if isinstance(monitor, dict) and monitor.get("focused") and monitor.get("name"):
            return str(monitor["name"])
    for monitor in monitors:
        if isinstance(monitor, dict) and monitor.get("name"):
            return str(monitor["name"])
    return ""


def choose_output(entries: Iterable[tuple[str, str]], focused: str = "") -> str:
    valid = [(str(name or ""), clean_path(path)) for name, path in entries]
    valid = [(name, path) for name, path in valid if path]
    if not valid:
        return ""
    if focused:
        for name, path in valid:
            if name == focused:
                return path
    return valid[0][1]


def parse_awww_json(raw: str, focused: str = "") -> str:
    """Parse awww/swww JSON output (namespace -> output list)."""
    try:
        document = json.loads(raw)
    except (TypeError, ValueError):
        return ""
    entries: list[tuple[str, str]] = []

    def walk(node: object, inherited_name: str = "") -> None:
        if isinstance(node, dict):
            name = str(node.get("name") or node.get("output") or inherited_name)
            displaying = node.get("displaying")
            if isinstance(displaying, dict):
                image = displaying.get("image")
                if image:
                    entries.append((name, str(image)))
            elif isinstance(displaying, str):
                match = re.match(r"\s*image:\s*(.+?)\s*$", displaying)
                if match:
                    entries.append((name, match.group(1)))
            for key, value in node.items():
                if key != "displaying":
                    walk(value, name or str(key))
        elif isinstance(node, list):
            for item in node:
                walk(item, inherited_name)

    walk(document)
    return choose_output(entries, focused)


def parse_query_text(raw: str, focused: str = "") -> str:
    """Parse the documented `query` text format used by awww and swww."""
    entries: list[tuple[str, str]] = []
    for line in str(raw or "").splitlines():
        marker = "currently displaying:"
        if marker in line:
            before, after = line.split(marker, 1)
            image = re.match(r"\s*image:\s*(.+?)\s*$", after)
            if not image:
                continue  # An output displaying a color is not a wallpaper file.
            # Strip the dimensions/scale section before splitting: swww uses
            # OUTPUT: SIZE, ... while awww uses NAMESPACE: OUTPUT: SIZE, ... .
            output_prefix = before.split(", scale", 1)[0]
            prefix_parts = [part.strip() for part in output_prefix.split(":") if part.strip()]
            output_name = prefix_parts[-2] if len(prefix_parts) >= 3 else (prefix_parts[0] if prefix_parts else "")
            entries.append((output_name, image.group(1)))
            continue
        # xwww variants commonly expose a direct `image: /path` line.
        image = re.search(r"(?:^|\s)image:\s*(.+?)\s*$", line)
        if image:
            entries.append(("", image.group(1)))
    return choose_output(entries, focused)


def parse_hyprpaper_listactive(raw: str, focused: str = "") -> str:
    """Parse `hyprctl hyprpaper listactive`: MONITOR: /absolute/path."""
    entries: list[tuple[str, str]] = []
    for line in str(raw or "").splitlines():
        if ":" not in line:
            continue
        monitor, path = line.split(":", 1)
        path = clean_path(path)
        if path:
            entries.append((monitor.strip(), path))
    return choose_output(entries, focused)




def parse_wpaperctl_all(raw: str, focused: str = "") -> str:
    """Parse wpaperd's `wpaperctl all-wallpapers` output."""
    entries: list[tuple[str, str]] = []
    for line in str(raw or "").splitlines():
        if ":" not in line:
            continue
        monitor, path = line.split(":", 1)
        path = path.strip()
        if len(path) >= 2 and path[0] == path[-1] and path[0] in ("\"", "'"):
            path = path[1:-1]
        entries.append((monitor.strip(), path))
    return choose_output(entries, focused)


def swaybg_wallpaper() -> str:
    """Fallback for swaybg sessions by reading its running process arguments."""
    proc = Path("/proc")
    try:
        entries = proc.iterdir()
    except OSError:
        return ""
    for entry in entries:
        if not entry.name.isdigit():
            continue
        try:
            args = (entry / "cmdline").read_bytes().decode(errors="replace").split("\0")
        except OSError:
            continue
        if not args or "swaybg" not in Path(args[0]).name:
            continue
        for index, arg in enumerate(args[:-1]):
            if arg in ("-i", "--image"):
                return clean_path(args[index + 1])
    return ""


def discover_live_wallpaper(run: Run = run_command) -> str:
    """Query the active backend; never fall back to a stale cache here."""
    focused = focused_output_name(run)

    for backend in ("awww", "swww"):
        # The JSON response names the output and image separately, avoiding
        # fragile parsing of dimensions, namespaces, and monitor labels.
        result = run([backend, "query", "-j"])
        if result.returncode == 0:
            path = parse_awww_json(result.stdout, focused)
            if path:
                return path
        result = run([backend, "query"])
        if result.returncode == 0:
            path = parse_query_text(result.stdout, focused)
            if path:
                return path

    result = run(["xwww", "query"])
    if result.returncode == 0:
        path = parse_query_text(result.stdout, focused)
        if path:
            return path

    result = run(["hyprctl", "hyprpaper", "listactive"])
    if result.returncode == 0:
        path = parse_hyprpaper_listactive(result.stdout, focused)
        if path:
            return path

    # wpaperd exposes its real per-output selection through this command.
    result = run(["wpaperctl", "all-wallpapers"])
    if result.returncode == 0:
        path = parse_wpaperctl_all(result.stdout, focused)
        if path:
            return path

    return swaybg_wallpaper()


def main() -> int:
    path = discover_live_wallpaper()
    if path:
        print(path)
        return 0
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
