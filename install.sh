#!/usr/bin/env bash
# Tinted installer (GPL-3.0). Run as your normal user from the repo folder.
set -euo pipefail
REPO=$(cd "$(dirname "$0")" && pwd)
QS_COMMIT=9b0f339b19057f4731bf3b48293307d7ef241671
[[ $EUID -ne 0 ]] || { echo "Do not run as root"; exit 1; }
. /etc/os-release
MISSING=()

RUN="hyprland hypridle hyprlock matugen rofi kitty cava btop playerctl brightnessctl cliphist grim slurp neovim awww"
case " $ID ${ID_LIKE:-} " in
  *" fedora "*)
    sudo dnf install -y dnf-plugins-core
    for c in nett00n/hyprland erikreider/swayosd scottames/awww; do sudo dnf copr enable -y "$c"; done
    add() { sudo dnf install -y "$@"; }
    BUILD="cmake ninja-build gcc-c++ git pkgconf-pkg-config qt6-qtbase-private-devel qt6-qtdeclarative-devel qt6-qtshadertools-devel qt6-qtwayland-devel spirv-tools cli11-devel wayland-devel wayland-protocols-devel libdrm-devel mesa-libgbm-devel vulkan-headers jemalloc-devel pipewire-devel pam-devel polkit-devel glib2-devel libxcb-devel qt6-qtwebengine qt6-qtsvg"
    RUN="$RUN swayosd kvantum qt5ct qt6ct" ;;
  *" arch "*)
    add() { sudo pacman -S --needed --noconfirm "$@"; }
    sudo pacman -Syu --noconfirm
    BUILD="base-devel cmake ninja git qt6-base qt6-declarative qt6-wayland qt6-svg qt6-shadertools qt6-webengine spirv-tools cli11 wayland wayland-protocols libdrm mesa vulkan-headers jemalloc libpipewire pam polkit glib2 libxcb"
    RUN="$RUN swayosd kvantum qt5ct qt6ct" ;;
  *" debian "*)
    sudo apt-get update
    add() { sudo apt-get install -y "$@"; }
    BUILD="build-essential cmake ninja-build git pkg-config qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-declarative-private-dev qt6-shadertools-dev qt6-wayland-dev qt6-wayland-private-dev spirv-tools libcli11-dev libwayland-dev wayland-protocols libdrm-dev libgbm-dev libvulkan-dev libjemalloc-dev libpipewire-0.3-dev libpam0g-dev libpolkit-agent-1-dev libglib2.0-dev libxcb1-dev qml6-module-qtwebengine qt6-svg-plugins"
    RUN="$RUN sway-osd qt-style-kvantum qt5ct qt6ct" ;;
  *) echo "Unsupported distro: $ID"; exit 1 ;;
esac

add $BUILD
for p in $RUN; do add "$p" || MISSING+=("$p"); done

# Quickshell with the WebEngine argv fix
WORK=$(mktemp -d)
git clone https://github.com/quickshell-mirror/quickshell.git "$WORK/qs"
git -C "$WORK/qs" checkout -q "$QS_COMMIT"
git -C "$WORK/qs" apply "$REPO/patches/webengine-argv.patch"
cmake -S "$WORK/qs" -B "$WORK/build" -GNinja -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$HOME/.local" -DCRASH_HANDLER=OFF -DDISTRIBUTOR="Tinted installer"
cmake --build "$WORK/build"
cmake --install "$WORK/build"
rm -rf "$WORK"

# Copy configs, backing up what is already there
BACKUP="$HOME/.config-backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$HOME/.config/cava" "$BACKUP"
for src in "$REPO"/config/*; do
  name=${src##*/}
  dst="$HOME/.config/$name"
  [[ -e $dst ]] && cp -a "$dst" "$BACKUP/"
  mkdir -p "$dst"
  cp -a "$src/." "$dst/"
  grep -rlIF /home/mello "$dst" | xargs -r -d '\n' sed -i "s|/home/mello|$HOME|g" || true
done

echo "Installed. Backup: $BACKUP"
((${#MISSING[@]} == 0)) || echo "Install these yourself: ${MISSING[*]}"
