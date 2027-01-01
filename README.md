<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/logo-dark.svg">
  <img src="assets/logo-light.svg" alt="Tinted logo" width="160">
</picture>

# Tinted

**Your wallpaper picks the colours. Your whole desktop follows.**

![Hyprland](https://img.shields.io/badge/Hyprland-Wayland-58a6ff)
![Quickshell](https://img.shields.io/badge/Quickshell-QML-41cd52)
![License](https://img.shields.io/badge/License-GPL--3.0-blue)

[Install](#install) · [How it works](#how-it-works) · [Keys](#keys) · [Docs](#docs)

</div>

## Screenshots

### Desktop

![Tinted desktop](assets/screenshots/desktop.png)

### Shell and tools

| Quick menu | Launcher |
|---|---|
| ![Quick menu](assets/screenshots/quick_menu.png) | ![Launcher](assets/screenshots/launcher.png) |

| Lock screen | Notifications |
|---|---|
| ![Lock screen](assets/screenshots/lock.png) | ![Notifications](assets/screenshots/notification.png) |

| Notification preview | Focus |
|---|---|
| ![Notification preview](assets/screenshots/notification_1.png) | ![Focus mode](assets/screenshots/focus.png) |

| Power menu | Theme |
|---|---|
| ![Power menu](assets/screenshots/power.png) | ![Theme settings](assets/screenshots/theme.png) |



## How it works

```mermaid
flowchart LR
    W[Wallpaper] --> M[Matugen]
    M --> C[Colour files]
    C --> Q[Quickshell: bar, panels, widgets, lock]
    C --> A[Kitty, Rofi, Qt, SwayOSD, btop, cava]
    H[Hyprland keybinds] -- qs ipc --> Q
```

## Install

> **Status:** not yet tested on a fresh install. Try it in a VM first.

For Fedora, Arch, Gentoo and Debian-based distros. Debian may lack some packages; the script lists what it could not install.

```bash
git clone https://github.com/avanishavaneeth/tinted-shell.git
cd tinted-shell
./install.sh
```

Preview first, without changing anything: `./install.sh --dry-run`

To add your own scripts and wallpapers to your copy of the repo, run `./collect.sh`.

The script installs packages, builds Quickshell with a WebEngine fix into `~/.local/bin/qs`, backs up the config folders it touches to `~/.config-backup-<date>`, then copies the Tinted configs.

Make sure `~/.local/bin` comes first in your `PATH`, so this `qs` is the one that runs. Check monitor settings in `~/.config/hypr/config/monitors.lua`, then log into Hyprland.

Some features need extra tools that the script does not install yet, such as NetworkManager, BlueZ, Tesseract (text from screenshots), wl-clipboard, KDE Connect, Yazi and Nautilus.

## Web preview

A phone-sized web view inside the launcher, using Qt WebEngine.

1. Press `Super + Space`.
2. Type `?` followed by your search, for example `? hyprland wiki`.
3. Press `Enter`.

It needs the patched Quickshell from `patches/`.

## Keys

| Shortcut | Action |
|---|---|
| `Super + Space` | Launcher |
| `Super + T` / `F` | Terminal / browser |
| `Super + Q` | Clock drawer |
| `Super + W` | Wallpaper picker |
| `Super + D` | Notifications |
| `Super + Z` | Settings |
| `Super + V` | Edit desktop widgets |
| `Super + G` | Default / Do Not Disturb / Focus |
| `Super + B` | Focus hub |
| `Super + X` | Region screenshot |
| `Super + C` | Clipboard |
| `Super + Y` | KDE Connect |
| `Super + Alt + S` | Voice note |
| `Super + I` | Lock |
| `Super + P` | Power menu |

Full list: [Keybindings](docs/KEYBINDINGS.md)

## Docs

| Guide | What is inside |
|---|---|
| [Keybindings](docs/KEYBINDINGS.md) | Every shortcut |
| [Design system](docs/DESIGN-SYSTEM.md) | Colours, shapes and motion |
| [Modes and design](docs/MODES-AND-DESIGN.md) | Do Not Disturb, Focus and more |
| [Shell internals](config/quickshell/README.md) | How the Quickshell code is organised |

## Layout

```
config/quickshell/   the shell (bar, panels, widgets, lock screen)
config/hypr/         Hyprland settings and keybinds
config/matugen/      colour templates
patches/             Quickshell WebEngine fix
docs/                guides
install.sh           installer
```

## Weather

With the location set to `0, 0`, it is guessed from your IP address. Set your own in Settings, under Weather.

## Credits and license

Built on [Hyprland](https://hypr.land), [Quickshell](https://quickshell.org) and [Matugen](https://github.com/InioX/matugen). The Neovim setup is based on [LazyVim](https://github.com/LazyVim/starter). Third-party files keep their own licenses, and distro logos belong to their owners.

Tinted is released under [GPL-3.0](LICENSE).
