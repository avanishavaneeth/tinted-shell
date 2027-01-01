<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/logo-dark.svg">
  <img src="assets/logo-light.svg" alt="Tinted logo" width="160">
</picture>

# Tinted

**Your wallpaper picks the colours. Your whole desktop follows.** A
desktop with a colour scheme. And a scheme for everything else.

![Hyprland](https://img.shields.io/badge/Hyprland-Wayland-58a6ff)
![Quickshell](https://img.shields.io/badge/Quickshell-QML-41cd52)
![License](https://img.shields.io/badge/License-GPL--3.0-blue)

[Install](#install) · [How it looks](#how-it-looks) · [Keys](#keys) ·
[Docs](#docs)

</div>

## How it looks

A quick tour of the desktop in action. Less talking, more showing.

<!--
To embed the video on GitHub:
1. Edit this README on GitHub.
2. Drag your MP4 into the editor below this heading.
3. Let GitHub upload it, then keep the generated attachment URL on its own line.
4. Save the README. GitHub will render the hosted video with playback controls.
&#10;Keep a copy of the video in assets/ too, if you want it included when people clone the repo.
-->

[Watch the desktop demo](assets/tinted-demo.mp4)

## Screenshots

A few snapshots. The desktop does clean up nicely for photos.

### Desktop

![Tinted desktop](assets/screenshots/desktop.png)

### Shell and tools

| Quick menu                                       | Launcher                                     |
|--------------------------------------------------|----------------------------------------------|
| ![Quick menu](assets/screenshots/quick_menu.png) | ![Launcher](assets/screenshots/launcher.png) |

| Lock screen                                 | Notifications                                         |
|---------------------------------------------|-------------------------------------------------------|
| ![Lock screen](assets/screenshots/lock.png) | ![Notifications](assets/screenshots/notification.png) |

| Notification preview                                           | Focus                                       |
|----------------------------------------------------------------|---------------------------------------------|
| ![Notification preview](assets/screenshots/notification_1.png) | ![Focus mode](assets/screenshots/focus.png) |

| Power menu                                  | Theme                                           |
|---------------------------------------------|-------------------------------------------------|
| ![Power menu](assets/screenshots/power.png) | ![Theme settings](assets/screenshots/theme.png) |

## Install

> **Heads-up:** Not tested on a fresh install yet. Try it in a VM first.
> Keep the surprises virtual.

Supports Fedora, Arch, Gentoo and Debian-based distros. Some Debian
packages may be unavailable; the installer reports what it can't
install.

``` bash
git clone https://github.com/avanishavaneeth/tinted-shell.git
cd tinted-shell
./install.sh
```

Want a preview before the makeover? Run a dry run:

``` bash
./install.sh --dry-run
```

The installer installs packages, builds patched Quickshell at
`~/.local/bin/qs`, backs up affected configs to
`~/.config-backup-<date>`, then copies the Tinted configs. Backup first,
glow-up second.

Put `~/.local/bin` first in your `PATH` so the patched `qs` runs. Check
your monitors in `~/.config/hypr/config/monitors.lua`, then log into
Hyprland.

Some features need extra tools that aren't installed by the script:
NetworkManager, BlueZ, Tesseract, wl-clipboard, KDE Connect, Yazi and
Nautilus. Think of them as the supporting cast.

## Web preview

A compact browser in the launcher, powered by Qt WebEngine. Small
window, wide web.

1.  Press `Super + Space`.
2.  Type `?` and your search, e.g. `? hyprland wiki`.
3.  Press `Enter`.

Requires the patched Quickshell in `patches/`. No patch, no browsing
party.

## Keys

| Shortcut          | Action                           |
|-------------------|----------------------------------|
| `Super + Space`   | Launcher                         |
| `Super + T` / `F` | Terminal / browser               |
| `Super + Q`       | Clock drawer                     |
| `Super + W`       | Wallpaper picker                 |
| `Super + D`       | Notifications                    |
| `Super + Z`       | Settings                         |
| `Super + V`       | Edit desktop widgets             |
| `Super + G`       | Default / Do Not Disturb / Focus |
| `Super + B`       | Focus hub                        |
| `Super + X`       | Region screenshot                |
| `Super + C`       | Clipboard                        |
| `Super + Y`       | KDE Connect                      |
| `Super + Alt + S` | Voice note                       |
| `Super + I`       | Lock                             |
| `Super + P`       | Power menu                       |

Full list: [Keybindings](docs/KEYBINDINGS.md) — key info, literally.

## Docs

| Guide                                          | What's inside                                        |
|------------------------------------------------|------------------------------------------------------|
| [Keybindings](docs/KEYBINDINGS.md)             | Every shortcut                                       |
| [Design system](docs/DESIGN-SYSTEM.md)         | Colours, shapes and motion                           |
| [Modes and design](docs/MODES-AND-DESIGN.md)   | Do Not Disturb, Focus and more                       |
| [Shell internals](config/quickshell/README.md) | How the Quickshell code is organised — no shell game |

## Layout

``` text
config/quickshell/   bar, panels, widgets and lock screen
config/hypr/         Hyprland settings and keybinds
config/matugen/      colour templates
patches/             Quickshell WebEngine fix
docs/                guides
assets/              screenshots and demo video
install.sh           installer
```

Everything has its place. Even the chaos is organised.

## Weather

If the location is `0, 0`, Tinted estimates it from your IP. Set your
location in Settings → Weather for a forecast that's less of a wild
guess.

## Credits and license

Built with [Hyprland](https://hypr.land),
[Quickshell](https://quickshell.org) and
[Matugen](https://github.com/InioX/matugen). The Neovim setup is based
on [LazyVim](https://github.com/LazyVim/starter). Third-party files
retain their own licenses; distro logos belong to their owners. Sharing
the credit, not the blame.

Tinted is licensed under [GPL-3.0](LICENSE).

------------------------------------------------------------------------

Still a work in progress. Bugs may occasionally be features in disguise.
If you fix one, let me know — two heads debug better than one.
