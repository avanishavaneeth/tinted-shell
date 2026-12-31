#!/usr/bin/env python3
"""
GTK Live Theme Reload Engine for Matugen
"""

from __future__ import annotations

import argparse
import json
import logging
import os
import shutil
import subprocess
import sys
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Dict, List, Optional

HOME = Path.home()
CONFIG_DIR = HOME / ".config"
MATUGEN_DIR = CONFIG_DIR / "matugen"
GTK3_DIR = CONFIG_DIR / "gtk-3.0"
GTK4_DIR = CONFIG_DIR / "gtk-4.0"
GTK3_SETTINGS = GTK3_DIR / "settings.ini"
GTK4_SETTINGS = GTK4_DIR / "settings.ini"
GTK3_CSS = GTK3_DIR / "gtk.css"
GTK4_CSS = GTK4_DIR / "gtk.css"
GIO_LIVE_MODULE = HOME / ".local/lib/gtk-live-css/libgtk-live-css.so"
DEFAULT_CONFIG = MATUGEN_DIR / "gtk-live-reload.toml"

INTERFACE_SCHEMA = "org.gnome.desktop.interface"
COLOR_SCHEME_KEY = "color-scheme"
GTK_THEME_KEY = "gtk-theme"
ICON_THEME_KEY = "icon-theme"
CURSOR_THEME_KEY = "cursor-theme"
CURSOR_SIZE_KEY = "cursor-size"
SAFE_TEMP_THEME = "Adwaita"

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s", datefmt="%H:%M:%S")
log = logging.getLogger("gtk-live-reload")


@dataclass
class GtkReloadConfig:
    mode: str = "default"
    gtk_theme: str = "Adwaita"
    # None means leave the active icon theme alone; themectl manages recolored icons.
    icon_theme: Optional[str] = None
    cursor_theme: str = "Adwaita"
    cursor_size: int = 24
    temp_theme: str = SAFE_TEMP_THEME
    force_gtk3_toggle: bool = True
    prefer_gsettings_for_gtk3: bool = True
    backup_enabled: bool = True
    dry_run: bool = False
    palette_json: Optional[Path] = None
    generate_gtk3_css: bool = True
    generate_gtk4_css: bool = True

    @classmethod
    def load(cls, path: Path | None = None) -> "GtkReloadConfig":
        cfg = cls()
        p = path or DEFAULT_CONFIG
        if not p.exists():
            return cfg
        try:
            try:
                import tomllib
                data = tomllib.loads(p.read_text())
            except ImportError:
                import tomli
                data = tomli.loads(p.read_text())
        except Exception as e:
            log.warning("Failed to parse %s: %s", p, e)
            return cfg
        section = data.get("gtk-live-reload", data)
        for key in ("mode", "gtk_theme", "cursor_theme", "cursor_size",
                    "temp_theme", "force_gtk3_toggle", "prefer_gsettings_for_gtk3",
                    "backup_enabled", "generate_gtk3_css", "generate_gtk4_css"):
            if key in section:
                setattr(cfg, key, section[key])
        # An explicit icon theme is still supported for standalone use. Empty / absent
        # means preserve the active theme (normally Quickshell-Icons-<palette hash>).
        icon_theme = section.get("icon_theme")
        if isinstance(icon_theme, str) and icon_theme.strip():
            cfg.icon_theme = icon_theme.strip()
        if "palette_json" in section and section["palette_json"]:
            cfg.palette_json = Path(os.path.expanduser(section["palette_json"]))
        return cfg


def run(cmd: List[str]) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, capture_output=True, text=True)


def gsettings_get(schema: str, key: str) -> Optional[str]:
    try:
        r = run(["gsettings", "get", schema, key])
        if r.returncode == 0:
            val = r.stdout.strip()
            if val.startswith("'") and val.endswith("'"):
                val = val[1:-1]
            return val
    except FileNotFoundError:
        pass
    return None


_SET_CACHE: Dict[tuple, str] = {}


def gsettings_set(schema: str, key: str, value: str, dry_run: bool = False, force: bool = False) -> bool:
    if dry_run:
        log.info("[dry-run] gsettings set %s %s %s", schema, key, value)
        return True
    # Skip repeats of a value already set during this run (icon/cursor/color-scheme were set several times).
    if not force and _SET_CACHE.get((schema, key)) == value:
        return True
    try:
        r = run(["gsettings", "set", schema, key, value])
        if r.returncode == 0:
            _SET_CACHE[(schema, key)] = value
        return r.returncode == 0
    except FileNotFoundError:
        log.error("gsettings not found")
        return False


def which(name: str) -> Optional[str]:
    return shutil.which(name)


BACKUP_ENABLED = True
BACKUP_KEEP = 3


def backup_file(path: Path) -> None:
    if not BACKUP_ENABLED or not path.exists():
        return
    ts = time.strftime("%Y%m%d-%H%M%S")
    bak = path.with_suffix(path.suffix + f".bak.{ts}")
    shutil.copy2(path, bak)
    log.info("Backup: %s", bak)
    # Keep only the newest few backups instead of one per run forever.
    for old in sorted(path.parent.glob(path.name + ".bak.*"))[:-BACKUP_KEEP]:
        try:
            old.unlink()
        except OSError:
            pass


def write_if_changed(path: Path, content: str) -> bool:
    """Write only when the content differs; back up only in that case."""
    try:
        if path.exists() and path.read_text() == content:
            log.info("Unchanged: %s", path)
            return False
    except OSError:
        pass
    backup_file(path)
    path.write_text(content)
    log.info("Wrote %s", path)
    return True


def ensure_dir(path: Path) -> None:
    path.mkdir(parents=True, exist_ok=True)


def theme_exists(theme_name: str, kind: str = "gtk") -> bool:
    if not theme_name:
        return False
    paths = []
    if kind == "gtk":
        paths = [HOME / ".themes" / theme_name, HOME / ".local/share/themes" / theme_name, Path("/usr/share/themes") / theme_name, Path("/run/current-system/sw/share/themes") / theme_name]
    else:
        paths = [HOME / ".icons" / theme_name, HOME / ".local/share/icons" / theme_name, Path("/usr/share/icons") / theme_name, Path("/run/current-system/sw/share/icons") / theme_name]
    return any(p.exists() for p in paths)




def existing_icon_theme(settings_path: Path) -> Optional[str]:
    """Return the icon theme already recorded in a GTK settings.ini, if any."""
    try:
        for line in settings_path.read_text().splitlines():
            key, sep, value = line.partition("=")
            if sep and key.strip() == "gtk-icon-theme-name":
                value = value.strip()
                return value or None
    except OSError:
        pass
    return None

def write_gtk3_settings(theme: str, icon: Optional[str], cursor: str, cursor_size: int, prefer_dark: bool, dry_run: bool = False) -> bool:
    ensure_dir(GTK3_DIR)
    # If icon_theme is unset, retain the stable value in settings.ini instead of
    # deleting it or replacing themectl's generated Quickshell-Icons theme.
    icon = icon or existing_icon_theme(GTK3_SETTINGS)
    lines = ["[Settings]", f"gtk-theme-name={theme}"]
    if icon:
        lines.append(f"gtk-icon-theme-name={icon}")
    lines.extend([
        f"gtk-cursor-theme-name={cursor}",
        f"gtk-cursor-theme-size={cursor_size}",
        f"gtk-application-prefer-dark-theme={'1' if prefer_dark else '0'}",
        "gtk-font-name=Sans 11",
        "gtk-xft-antialias=1",
        "gtk-xft-hinting=1",
        "gtk-xft-hintstyle=hintslight",
        "gtk-xft-rgba=rgb",
    ])
    content = "\n".join(lines) + "\n"
    if dry_run:
        log.info("[dry-run] would write %s", GTK3_SETTINGS)
        return True
    write_if_changed(GTK3_SETTINGS, content)
    return True


def notify_gtk3_theme_change(final_theme: str, temp_theme: str, dry_run: bool = False) -> bool:
    if not theme_exists(temp_theme, "gtk") or not theme_exists(final_theme, "gtk"):
        log.warning("Theme not found – skipping toggle")
        return False
    if dry_run:
        log.info("[dry-run] would toggle %s -> %s -> %s", final_theme, temp_theme, final_theme)
        return True
    if which("gsettings"):
        gsettings_set(INTERFACE_SCHEMA, GTK_THEME_KEY, temp_theme, force=True)
        time.sleep(0.15)
        gsettings_set(INTERFACE_SCHEMA, GTK_THEME_KEY, final_theme, force=True)
        log.info("GTK3 theme toggle completed")
        return True
    return True


def apply_gtk3(cfg: GtkReloadConfig) -> bool:
    prefer_dark = cfg.mode == "dark"
    ok = write_gtk3_settings(cfg.gtk_theme, cfg.icon_theme, cfg.cursor_theme, cfg.cursor_size, prefer_dark, cfg.dry_run)
    if not ok:
        return False
    if cfg.prefer_gsettings_for_gtk3 and which("gsettings"):
        gsettings_set(INTERFACE_SCHEMA, GTK_THEME_KEY, cfg.gtk_theme, cfg.dry_run)
        if cfg.icon_theme:
            gsettings_set(INTERFACE_SCHEMA, ICON_THEME_KEY, cfg.icon_theme, cfg.dry_run)
        gsettings_set(INTERFACE_SCHEMA, CURSOR_THEME_KEY, cfg.cursor_theme, cfg.dry_run)
        gsettings_set(INTERFACE_SCHEMA, CURSOR_SIZE_KEY, str(cfg.cursor_size), cfg.dry_run)
    if cfg.force_gtk3_toggle:
        notify_gtk3_theme_change(cfg.gtk_theme, cfg.temp_theme, cfg.dry_run)
    return True


def color_scheme_value(mode: str) -> str:
    return {"dark": "prefer-dark", "light": "prefer-light"}.get(mode, "default")


def apply_gtk4(cfg: GtkReloadConfig) -> bool:
    scheme = color_scheme_value(cfg.mode)
    ok = gsettings_set(INTERFACE_SCHEMA, COLOR_SCHEME_KEY, scheme, cfg.dry_run)
    if cfg.icon_theme:
        gsettings_set(INTERFACE_SCHEMA, ICON_THEME_KEY, cfg.icon_theme, cfg.dry_run)
    gsettings_set(INTERFACE_SCHEMA, CURSOR_THEME_KEY, cfg.cursor_theme, cfg.dry_run)
    gsettings_set(INTERFACE_SCHEMA, CURSOR_SIZE_KEY, str(cfg.cursor_size), cfg.dry_run)
    ensure_dir(GTK4_DIR)
    if not cfg.dry_run:
        lines = [
            "[Settings]",
            f"gtk-application-prefer-dark-theme={'1' if cfg.mode == 'dark' else '0'}",
            f"gtk-theme-name={cfg.gtk_theme}",
        ]
        icon_theme = cfg.icon_theme or existing_icon_theme(GTK4_SETTINGS)
        if icon_theme:
            lines.append(f"gtk-icon-theme-name={icon_theme}")
        lines.extend([
            f"gtk-cursor-theme-name={cfg.cursor_theme}",
            f"gtk-cursor-theme-size={cfg.cursor_size}",
        ])
        write_if_changed(GTK4_SETTINGS, "\n".join(lines) + "\n")
    return ok


def portal_color_scheme() -> Optional[str]:
    if not which("gdbus"):
        return None
    try:
        r = run(["gdbus", "call", "--session", "--dest", "org.freedesktop.portal.Desktop",
                 "--object-path", "/org/freedesktop/portal/desktop",
                 "--method", "org.freedesktop.portal.Settings.Read",
                 "org.freedesktop.appearance", "color-scheme"])
        if r.returncode != 0:
            return None
        out = r.stdout.strip()
        if "uint32 1" in out:
            return "prefer-dark"
        if "uint32 2" in out:
            return "prefer-light"
        return "default"
    except Exception:
        return None


def apply_portal(cfg: GtkReloadConfig) -> bool:
    scheme = color_scheme_value(cfg.mode)
    ok = gsettings_set(INTERFACE_SCHEMA, COLOR_SCHEME_KEY, scheme, cfg.dry_run)
    if cfg.dry_run:
        return True
    time.sleep(0.2)
    reported = portal_color_scheme()
    if reported is None:
        log.warning("Could not query portal")
        return ok
    log.info("Portal reports color-scheme = %s", reported)
    return True


def apply_icons(cfg: GtkReloadConfig) -> bool:
    if not cfg.icon_theme:
        log.info("Icon theme unchanged: delegated to themectl.py (recolored icon theme)")
        return True
    return gsettings_set(INTERFACE_SCHEMA, ICON_THEME_KEY, cfg.icon_theme, cfg.dry_run)


def apply_cursor(cfg: GtkReloadConfig) -> bool:
    ok1 = gsettings_set(INTERFACE_SCHEMA, CURSOR_THEME_KEY, cfg.cursor_theme, cfg.dry_run)
    ok2 = gsettings_set(INTERFACE_SCHEMA, CURSOR_SIZE_KEY, str(cfg.cursor_size), cfg.dry_run)
    return ok1 and ok2


def load_palette(path: Path) -> Dict[str, Any]:
    if not path or not path.exists():
        return {}
    try:
        return json.loads(path.read_text())
    except Exception:
        return {}


def generate_gtk_css(palette: Dict[str, Any], is_dark: bool) -> str:
    """Build a richer GTK3/GTK4 CSS from the quickshell/matugen palette.

    theme.wallpaper.json keys: bg, fg, label, label2, onWallAccent, fill2, fill3,
    hairline, surface2, notchColor, danger, …
    Also accepts nested Material-style colors.surface.default.hex etc.
    """
    def c(keys: tuple, fallback: str) -> str:
        colors = palette.get("colors", {})
        for key in keys:
            if key in palette and isinstance(palette[key], str) and palette[key].startswith("#"):
                return str(palette[key])
            if key in colors and isinstance(colors[key], str) and colors[key].startswith("#"):
                return str(colors[key])
            # nested material: colors.surface.default.hex
            if "." in key:
                node = palette
                ok = True
                for part in key.split("."):
                    if isinstance(node, dict) and part in node:
                        node = node[part]
                    else:
                        ok = False
                        break
                if ok and isinstance(node, str) and node.startswith("#"):
                    return node
        return fallback

    bg      = c(("bg", "surface", "colors.surface.default.hex"),
                "#1e1e2e" if is_dark else "#eff1f5")
    fg      = c(("fg", "on_surface", "colors.on_surface.default.hex"),
                "#cdd6f4" if is_dark else "#4c4f69")
    accent  = c(("onWallAccent", "primary", "notchColor", "colors.primary.default.hex"),
                "#89b4fa" if is_dark else "#1e66f5")
    label2  = c(("label2", "hairline", "outline", "colors.outline.default.hex"),
                "#919191" if is_dark else "#6c6f85")
    surface = c(("fill3", "surface2", "surface_container", "colors.surface_container.default.hex"),
                "#1f1f1f" if is_dark else "#e6e9ef")
    surface2= c(("surface2", "fill3", "colors.surface_container_high.default.hex"),
                "#2a2a2a" if is_dark else "#dce0e8")
    fill2   = c(("fill2", "colors.surface_container_lowest.default.hex"),
                "#0e0e0e" if is_dark else "#fafafa")
    danger  = c(("danger", "error", "colors.error.default.hex"),
                "#ffb4ab" if is_dark else "#c01c28")
    # Pick readable text on accent by relative luminance
    def _lum(hexcol: str) -> float:
        h = hexcol.lstrip("#")
        if len(h) != 6:
            return 0.5
        r, g, b = int(h[0:2], 16) / 255, int(h[2:4], 16) / 255, int(h[4:6], 16) / 255
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    on_accent = "#000000" if _lum(accent) > 0.55 else "#ffffff"

    return f"""/* Generated by gtk-live-reload.py – matugen / quickshell palette */
@define-color theme_bg_color {bg};
@define-color theme_fg_color {fg};
@define-color theme_base_color {bg};
@define-color theme_text_color {fg};
@define-color theme_selected_bg_color {accent};
@define-color theme_selected_fg_color {on_accent};
@define-color selected_bg_color {accent};
@define-color selected_fg_color {on_accent};
@define-color accent_color {accent};
@define-color accent_bg_color {accent};
@define-color accent_fg_color {on_accent};
@define-color borders {label2};
@define-color theme_unfocused_bg_color {surface};
@define-color theme_unfocused_fg_color {label2};
@define-color insensitive_bg_color {surface};
@define-color insensitive_fg_color {label2};
@define-color error_color {danger};

:root {{
  --accent-bg-color: {accent};
  --accent-fg-color: {on_accent};
  --accent-color: {accent};
  --window-bg-color: {bg};
  --window-fg-color: {fg};
  --view-bg-color: {bg};
  --view-fg-color: {fg};
  --headerbar-bg-color: {surface};
  --headerbar-fg-color: {fg};
  --headerbar-backdrop-color: {bg};
  --sidebar-bg-color: {fill2};
  --sidebar-fg-color: {fg};
  --sidebar-backdrop-color: {bg};
  --card-bg-color: {surface};
  --card-fg-color: {fg};
  --popover-bg-color: {surface2};
  --popover-fg-color: {fg};
  --dialog-bg-color: {surface};
  --dialog-fg-color: {fg};
  --destructive-bg-color: {danger};
  --destructive-fg-color: {on_accent};
}}

/* Core surfaces */
window, .background, .view {{
  background-color: {bg};
  color: {fg};
}}
headerbar, .titlebar, .top-bar {{
  background-color: {surface};
  color: {fg};
}}
popover, .popover, menu, .menu, .context-menu {{
  background-color: {surface2};
  color: {fg};
  border-color: {label2};
}}
.card, .content, notebook > stack > box {{
  background-color: {surface};
  color: {fg};
}}
sidebar, .sidebar, .navigation-sidebar {{
  background-color: {fill2};
  color: {fg};
}}

/* Selection & accent */
*:selected, .selected, row:selected, list row:selected {{
  background-color: {accent};
  color: {on_accent};
}}
check, radio, switch:checked, .suggested-action {{
  background-color: {accent};
  color: {on_accent};
  border-color: {accent};
}}
button.suggested-action, .suggested-action {{
  background-color: {accent};
  color: {on_accent};
}}
button.destructive-action, .destructive-action {{
  background-color: {danger};
  color: {on_accent};
}}

/* Borders & separators */
separator, .separator, border {{
  color: {label2};
  border-color: {label2};
}}
entry, spinbutton, combobox, searchbar {{
  background-color: {surface};
  color: {fg};
  border-color: {label2};
}}
"""


def apply_css(cfg: GtkReloadConfig) -> None:
    if not cfg.palette_json:
        return
    palette = load_palette(cfg.palette_json)
    if not palette:
        return
    css = generate_gtk_css(palette, cfg.mode == "dark")
    if cfg.generate_gtk3_css:
        ensure_dir(GTK3_DIR)
        if not cfg.dry_run:
            write_if_changed(GTK3_CSS, css)
    if cfg.generate_gtk4_css:
        ensure_dir(GTK4_DIR)
        if not cfg.dry_run:
            write_if_changed(GTK4_CSS, css)


def diagnose() -> int:
    print("=== GTK Live Reload Diagnostics ===\n")
    print("--- Tools ---")
    for t in ("gsettings", "gdbus", "dconf", "matugen", "python3"):
        print(f"  {t:12} : {which(t) or 'MISSING'}")
    print("\n--- GSettings ---")
    for key in (COLOR_SCHEME_KEY, GTK_THEME_KEY, ICON_THEME_KEY, CURSOR_THEME_KEY, CURSOR_SIZE_KEY):
        print(f"  {key:20} = {gsettings_get(INTERFACE_SCHEMA, key)}")
    print("\n--- Portal ---")
    print(f"  reported = {portal_color_scheme()}")
    print("\n--- GTK Live CSS module ---")
    print(f"  module   = {'present' if GIO_LIVE_MODULE.is_file() else 'missing'} ({GIO_LIVE_MODULE})")
    print(f"  env path = {os.environ.get('GIO_EXTRA_MODULES', '(not set in this process)')}")
    print("\n--- Files ---")
    for f in (GTK3_SETTINGS, GTK4_SETTINGS, GTK3_CSS, GTK4_CSS, DEFAULT_CONFIG):
        print(f"  {f}  [{'yes' if f.exists() else 'no'}]")
    return 0


def status() -> int:
    print(f"color-scheme : {gsettings_get(INTERFACE_SCHEMA, COLOR_SCHEME_KEY)}")
    print(f"gtk-theme    : {gsettings_get(INTERFACE_SCHEMA, GTK_THEME_KEY)}")
    print(f"icon-theme   : {gsettings_get(INTERFACE_SCHEMA, ICON_THEME_KEY)}")
    print(f"cursor-theme : {gsettings_get(INTERFACE_SCHEMA, CURSOR_THEME_KEY)} ({gsettings_get(INTERFACE_SCHEMA, CURSOR_SIZE_KEY)})")
    print(f"portal       : {portal_color_scheme()}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("command", nargs="?", default="apply",
                        choices=["apply", "gtk3", "gtk4", "portal", "icons", "cursor", "diagnose", "status", "css"])
    parser.add_argument("--mode", choices=["dark", "light", "default"])
    parser.add_argument("--config", type=Path)
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--verbose", "-v", action="store_true")
    parser.add_argument("--palette", type=Path)
    args = parser.parse_args()

    if args.verbose:
        log.setLevel(logging.DEBUG)

    global BACKUP_ENABLED
    cfg = GtkReloadConfig.load(args.config)
    BACKUP_ENABLED = cfg.backup_enabled
    if args.mode:
        cfg.mode = args.mode
    if args.dry_run:
        cfg.dry_run = True
    if args.palette:
        cfg.palette_json = args.palette

    if args.command == "diagnose":
        return diagnose()
    if args.command == "status":
        return status()

    log.info("Mode=%s  theme=%s  icon=%s  cursor=%s", cfg.mode, cfg.gtk_theme, cfg.icon_theme or "(preserve active)", cfg.cursor_theme)
    success = True
    if args.command in ("apply", "gtk3"):
        success = apply_gtk3(cfg) and success
    if args.command in ("apply", "gtk4"):
        success = apply_gtk4(cfg) and success
    if args.command in ("apply", "portal"):
        success = apply_portal(cfg) and success
    if args.command in ("apply", "icons"):
        success = apply_icons(cfg) and success
    if args.command in ("apply", "cursor"):
        success = apply_cursor(cfg) and success
    if args.command in ("apply", "css"):
        apply_css(cfg)

    if success:
        log.info("Completed successfully")
        return 0
    return 1


if __name__ == "__main__":
    sys.exit(main())
