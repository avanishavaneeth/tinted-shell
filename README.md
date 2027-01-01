::: {align="center"}
`<picture>`{=html}
`<source media="(prefers-color-scheme: dark)" srcset="assets/logo-dark.svg">`{=html}
`<img src="assets/logo-light.svg" alt="Tinted logo" width="160">`{=html}
`</picture>`{=html}

# Tinted

**Your wallpaper picks the colours. Your whole desktop follows.** A
desktop with a colour scheme. And a scheme for everything else.

![Hyprland](https://img.shields.io/badge/Hyprland-Wayland-58a6ff)
![Quickshell](https://img.shields.io/badge/Quickshell-QML-41cd52)
![License](https://img.shields.io/badge/License-GPL--3.0-blue)

[Install](#install) · [How it works](#how-it-works) · [Keys](#keys) ·
[Docs](#docs)
:::

## Screenshots

A quick look around. Yes, the desktop cleans up nicely for photos.

### Desktop

![Tinted desktop](assets/screenshots/desktop.png)

### Shell and tools

  -----------------------------------------------------------------------------------------
  Quick menu                                 Launcher
  ------------------------------------------ ----------------------------------------------
  ![Quick                                    ![Launcher](assets/screenshots/launcher.png)
  menu](assets/screenshots/quick_menu.png)   

  -----------------------------------------------------------------------------------------

  ----------------------------------------------------------------------------------------------
  Lock screen                            Notifications
  -------------------------------------- -------------------------------------------------------
  ![Lock                                 ![Notifications](assets/screenshots/notification.png)
  screen](assets/screenshots/lock.png)   

  ----------------------------------------------------------------------------------------------

  ---------------------------------------------------------------------------------------
  Notification preview                              Focus
  ------------------------------------------------- -------------------------------------
  ![Notification                                    ![Focus
  preview](assets/screenshots/notification_1.png)   mode](assets/screenshots/focus.png)

  ---------------------------------------------------------------------------------------

  -------------------------------------------------------------------------------
  Power menu                            Theme
  ------------------------------------- -----------------------------------------
  ![Power                               ![Theme
  menu](assets/screenshots/power.png)   settings](assets/screenshots/theme.png)

  -------------------------------------------------------------------------------

## How it works

Wallpaper in, matching colours out. Matugen generates the palette;
Quickshell and the other apps put it to work. A pretty well-coloured
chain reaction.

``` mermaid
flowchart LR
    W[Wallpaper] --> M[Matugen]
    M --> C[Colour files]
    C --> Q[Quickshell: bar, panels, widgets, lock]
    C --> A[Kitty, Rofi, Qt, SwayOSD, btop, cava]
    H[Hyprland keybinds] -- qs ipc --> Q
```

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
2.  Type `?` and your search, e.g. `? hyprland wiki`.
3.  Press `Enter`.

Requires the patched Quickshell in `patches/`. No patch, no browsing
party.

## Keys

  Shortcut            Action
  ------------------- ----------------------------------
  `Super + Space`     Launcher
  `Super + T` / `F`   Terminal / browser
  `Super + Q`         Clock drawer
  `Super + W`         Wallpaper picker
  `Super + D`         Notifications
  `Super + Z`         Settings
  `Super + V`         Edit desktop widgets
  `Super + G`         Default / Do Not Disturb / Focus
  `Super + B`         Focus hub
  `Super + X`         Region screenshot
  `Super + C`         Clipboard
  `Super + Y`         KDE Connect
  `Super + Alt + S`   Voice note
  `Super + I`         Lock
  `Super + P`         Power menu

Full list: [Keybindings](docs/KEYBINDINGS.md) --- key info, literally.

## Docs

  -----------------------------------------------------------------------------
  Guide                                     What's inside
  ----------------------------------------- -----------------------------------
  [Keybindings](docs/KEYBINDINGS.md)        Every shortcut

  [Design system](docs/DESIGN-SYSTEM.md)    Colours, shapes and motion

  [Modes and                                Do Not Disturb, Focus and more
  design](docs/MODES-AND-DESIGN.md)         

  [Shell                                    How the Quickshell code is
  internals](config/quickshell/README.md)   organised --- no shell game
  -----------------------------------------------------------------------------

## Layout

``` text
config/quickshell/   bar, panels, widgets and lock screen
config/hypr/         Hyprland settings and keybinds
config/matugen/      colour templates
patches/             Quickshell WebEngine fix
docs/                guides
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
If you fix one, let me know --- two heads debug better than one.
