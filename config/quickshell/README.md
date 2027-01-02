# Tinted

A Quickshell desktop shell for Hyprland, themed by Matugen. Works on laptops and desktop PCs.

## Install (Fedora package names)
1. Install Hyprland, Quickshell and Matugen.
2. `sudo dnf install python3 wl-clipboard wf-recorder slurp pulseaudio-utils ffmpeg-free neovim papers brightnessctl cava`
3. Back up any existing `~/.config/quickshell`, then copy this folder there.
4. Start it with `qs`.

Optional:
- `scripts/set-default-apps.sh`: code opens in Neovim, PDFs in a PDF reader. **Changes your default apps.**
- `scripts/setup-stt.sh`: local speech to text (downloads a model).

## Keybinds to add in Hyprland
`qs ipc call recorder toggle` opens the recorder. `... recorder sound` and `... recorder clip` record directly.

## Your settings
- `focus.json`: Obsidian vault and document folders.
- `secrets.example.json`: copy to `secrets.json` for API keys. Never publish `secrets.json`.
- Weather: with no location set, your location is guessed from your IP address (ipwho.is).
  Set one, or turn weather off, in Settings.

## Layout
`core/` shared state, `bar/`, `panels/`, `widgets/`, `focus/`, `lock/`, `scripts/` helpers, `assets/` icons.
