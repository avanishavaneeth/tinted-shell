#!/usr/bin/env bash
# Tinted installer (GPL-3.0). Run as your normal user from the repo folder.
set -euo pipefail
REPO=$(cd "$(dirname "$0")" && pwd)
QS_COMMIT=9b0f339b19057f4731bf3b48293307d7ef241671
[[ $EUID -ne 0 ]] || { echo "Do not run as root"; exit 1; }
. /etc/os-release
MISSING=()
PREP=true
LOG="$HOME/tinted-install.log"; : >"$LOG"

B=$'\e[1m' D=$'\e[2m' G=$'\e[32m' Y=$'\e[33m' R=$'\e[31m' C=$'\e[36m' N=$'\e[0m'
# Spinning logo: frames.txt holds 24 frames of 16 lines each
can_spin() { [[ -t 1 && -f $REPO/frames.txt ]] && (( $(tput lines 2>/dev/null || echo 0) >= 20 )); }
frame() { local l; for l in "${FRAMES[@]:$(($1 % 24 * 16)):16}"; do printf '\e[K%s%s%s\n' "$C" "$l" "$N"; done; }
# Loading bar. Ninja writes [done/total] to the log while compiling;
# this reads the newest one written since the current step started.
progress() {
  local now done_n total pct full bar empty
  now=$(tail -c +"$1" "$LOG" | grep -ao '^\[[0-9]*/[0-9]*\]' | tail -n 1 | tr -d '[]') || return 0
  [[ -n $now ]] || return 0
  done_n=${now%/*} total=${now#*/}
  (( total > 0 )) || return 0
  pct=$((done_n * 100 / total)) full=$((done_n * 20 / total))
  printf -v bar '%*s' "$full" ''; printf -v empty '%*s' $((20 - full)) ''
  printf ' [%s%s] %d%% (%s)' "${bar// /#}" "${empty// /-}" "$pct" "$now"
}
# like step, but with the logo turning while the command runs
step_logo() {
  local label=$1 i=0 pid
  can_spin || { step "$@"; return; }
  shift
  local start=$(( $(wc -c <"$LOG") + 1 ))
  "$@" </dev/null >>"$LOG" 2>&1 & pid=$!
  printf '\e[?25l'
  while kill -0 "$pid" 2>/dev/null; do
    frame $((i++)); printf '\e[K   %s%s\r\e[16A' "$label" "$(progress "$start")"; sleep 0.12
  done
  printf '\e[J\e[?25h'
  if wait "$pid"; then printf '   %s✓%s %s\n' "$G" "$N" "$label"
  else printf '   %s✗%s %s\n' "$R" "$N" "$label"; return 1; fi
}
banner() {
  clear 2>/dev/null || true
  printf '\n'
  if can_spin; then
    mapfile -t FRAMES <"$REPO/frames.txt"
    local i; for ((i=0; i<24; i++)); do frame "$i"; sleep 0.07; printf '\e[16A'; done
  fi
  printf '%s' "$C"
  if [[ -f $REPO/art.txt ]]; then cat "$REPO/art.txt"; else
    printf '   ▀█▀ █ █▄ █ ▀█▀ █▀▀ █▀▄\n    █  █ █ ▀█  █  ██▄ █▄▀\n'
  fi
  printf '%s\n   %s%s · log: %s%s\n' "$N" "$D" "${PRETTY_NAME:-$ID}" "$LOG" "$N"
}
section() { printf '\n %s%s%s\n' "$B" "$1" "$N"; }
# step "label" command... : animated spinner, output goes to the log
step() {
  local label=$1 f='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏' i=0 pid; shift
  local start=$(( $(wc -c <"$LOG") + 1 ))
  "$@" </dev/null >>"$LOG" 2>&1 & pid=$!
  while [[ -t 1 ]] && kill -0 "$pid" 2>/dev/null; do
    printf '\r\e[K   %s%s%s %s%s' "$C" "${f:i++%10:1}" "$N" "$label" "$(progress "$start")"; sleep 0.1
  done
  if wait "$pid"; then printf '\r\e[K   %s✓%s %s\n' "$G" "$N" "$label"
  else printf '\r\e[K   %s✗%s %s\n' "$R" "$N" "$label"; return 1; fi
}
die() { printf '\n %sStopped.%s Last lines of the log:\n' "$R" "$N"; tail -n 15 "$LOG"; exit 1; }
confirm() { local a; read -rp "   $1 [y/N] " a; [[ $a == [yY]* ]]; }
fedora_prep() {
  sudo dnf install -y dnf-plugins-core && for c in nett00n/hyprland erikreider/swayosd scottames/awww; do
    sudo dnf copr enable -y "$c" || return 1; done
}

RUN="fish hyprland hypridle hyprlock matugen rofi kitty cava btop playerctl brightnessctl cliphist grim slurp neovim awww"
# Distro jokes. All in good fun. Derivatives get their parent's joke.
roast() {
  case $1 in
    arch) echo "Arch Linux: mid. Gentoo: peak." ;;
    gentoo) echo "Peak. See you when it finishes compiling." ;;
    fedora) echo "Linus uses it." ;;
    rhel) echo "Red Hat? Paying for Linux, are we?" ;;
    opensuse*|suse) echo "Did you choose it because of its name?" ;;
    kali) echo "Dr. Robot, is that you?" ;;
    debian) echo "How was your hip replacement?" ;;
    *) return 1 ;;
  esac
}
joke() {
  local j p
  if ! j=$(roast "$ID"); then
    j="Excuse me, who are you?"
    for p in ${ID_LIKE:-}; do
      if j=$(roast "$p"); then
        [[ $p == debian ]] && j="How's your hip replacement?"
        j="Oh, you're a son of ${p^}. $j"; break
      fi
      j="Excuse me, who are you?"
    done
  fi
  printf '\n   %s%s%s\n   %s(Just jokes. Every distro is welcome to be teased.)%s\n' "$Y" "$j" "$N" "$D" "$N"
}

case " $ID ${ID_LIKE:-} " in
  *" opensuse-tumbleweed "*)
    PREP="sudo zypper --non-interactive refresh"
    add() { sudo zypper --non-interactive install "$@"; }
    BUILD="cmake ninja gcc-c++ git pkgconf-pkg-config qt6-base-devel qt6-base-private-devel qt6-declarative-devel qt6-declarative-private-devel qt6-shadertools-devel qt6-wayland-devel spirv-tools cli11-devel wayland-devel wayland-protocols-devel libdrm-devel libgbm-devel vulkan-devel jemalloc-devel pipewire-devel pam-devel polkit-devel glib2-devel libxcb-devel"
    RUN="fish hyprland hypridle hyprlock matugen rofi kitty cava btop playerctl brightnessctl cliphist grim slurp neovim awww SwayOSD kvantum-qt6 qt5ct qt6ct"
    EXTRA="NetworkManager bluez pipewire wireplumber wl-clipboard tesseract-ocr libnotify-tools nautilus ffmpeg ImageMagick jq curl xdg-utils zenity upower qt6-webengine-imports qt6-declarative-imports" ;;
  *" fedora "*)
    PREP=fedora_prep
    add() { sudo dnf install -y "$@"; }
    BUILD="cmake ninja-build gcc-c++ git pkgconf-pkg-config qt6-qtbase-private-devel qt6-qtdeclarative-devel qt6-qtshadertools-devel qt6-qtwayland-devel spirv-tools cli11-devel wayland-devel wayland-protocols-devel libdrm-devel mesa-libgbm-devel vulkan-headers jemalloc-devel pipewire-devel pam-devel polkit-devel glib2-devel libxcb-devel qt6-qtwebengine qt6-qtsvg"
    RUN="$RUN swayosd kvantum qt5ct qt6ct"
    EXTRA="NetworkManager bluez pipewire pipewire-utils pipewire-pulseaudio wireplumber pulseaudio-utils wl-clipboard tesseract tesseract-langpack-eng libnotify kde-connect nautilus yazi ffmpeg-free ImageMagick jq curl xdg-utils zenity upower lm_sensors hyprpolkitagent hyprsunset xdg-desktop-portal-hyprland python3-pillow python3-numpy rsms-inter-fonts firefox" ;;
  *" artix "*)
    add() { sudo pacman -S --needed --noconfirm "$@"; }
    PREP="sudo pacman -Syu --noconfirm"
    BUILD="base-devel cmake ninja git qt6-base qt6-declarative qt6-wayland qt6-svg qt6-shadertools qt6-webengine spirv-tools cli11 wayland wayland-protocols libdrm mesa vulkan-headers jemalloc libpipewire pam polkit glib2 libxcb"
    RUN="$RUN swayosd kvantum qt5ct qt6ct"
    EXTRA="networkmanager bluez bluez-utils pipewire pipewire-pulse wireplumber libpulse wl-clipboard tesseract tesseract-data-eng libnotify kdeconnect nautilus yazi ffmpeg imagemagick jq curl xdg-utils zenity upower lm_sensors hyprpolkitagent hyprsunset xdg-desktop-portal-hyprland python-pillow python-numpy inter-font firefox"
    INIT=openrc; command -v dinitctl >/dev/null && INIT=dinit
    EXTRA="$EXTRA bluez-$INIT networkmanager-$INIT" ;;
  *" arch "*)
    add() { sudo pacman -S --needed --noconfirm "$@"; }
    PREP="sudo pacman -Syu --noconfirm"
    BUILD="base-devel cmake ninja git qt6-base qt6-declarative qt6-wayland qt6-svg qt6-shadertools qt6-webengine spirv-tools cli11 wayland wayland-protocols libdrm mesa vulkan-headers jemalloc libpipewire pam polkit glib2 libxcb"
    RUN="$RUN swayosd kvantum qt5ct qt6ct"
    EXTRA="networkmanager bluez bluez-utils pipewire pipewire-pulse wireplumber libpulse wl-clipboard tesseract tesseract-data-eng libnotify kdeconnect nautilus yazi ffmpeg imagemagick jq curl xdg-utils zenity upower lm_sensors hyprpolkitagent hyprsunset xdg-desktop-portal-hyprland python-pillow python-numpy inter-font power-profiles-daemon firefox" ;;
  *" debian "*)
    PREP="sudo apt-get update"
    add() { sudo apt-get install -y "$@"; }
    BUILD="build-essential cmake ninja-build git pkg-config qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-declarative-private-dev qt6-shadertools-dev qt6-wayland-dev qt6-wayland-private-dev spirv-tools libcli11-dev libwayland-dev wayland-protocols libdrm-dev libgbm-dev libvulkan-dev libjemalloc-dev libpipewire-0.3-dev libpam0g-dev libpolkit-agent-1-dev libglib2.0-dev libxcb1-dev qml6-module-qtwebengine qt6-svg-plugins"
    RUN="$RUN sway-osd qt-style-kvantum qt5ct qt6ct"
    EXTRA="network-manager bluez pipewire pipewire-pulse pipewire-bin wireplumber pulseaudio-utils wl-clipboard tesseract-ocr libnotify-bin kdeconnect nautilus ffmpeg imagemagick jq curl xdg-utils zenity upower lm-sensors hyprpolkitagent hyprsunset xdg-desktop-portal-hyprland python3-pil python3-numpy fonts-inter power-profiles-daemon firefox-esr qml6-module-qtquick-controls qml6-module-qtquick-layouts qml6-module-qtquick-dialogs qml6-module-qtquick-effects qml6-module-qtquick-shapes qml6-module-qt-labs-folderlistmodel" ;;
  *" gentoo "*)
    PREP=gentoo_prep
    add() { sudo emerge --noreplace --ask=n "$@"; }
    BUILD="dev-build/cmake dev-build/ninja dev-vcs/git virtual/pkgconfig dev-qt/qtbase dev-qt/qtdeclarative dev-qt/qtshadertools dev-qt/qtwayland dev-qt/qtsvg dev-qt/qtwebengine dev-util/spirv-tools dev-cpp/cli11 dev-libs/wayland dev-libs/wayland-protocols x11-libs/libdrm media-libs/mesa dev-util/vulkan-headers dev-libs/jemalloc media-video/pipewire sys-libs/pam sys-auth/polkit dev-libs/glib x11-libs/libxcb"
    RUN="app-shells/fish gui-wm/hyprland gui-apps/hypridle gui-apps/hyprlock x11-terms/kitty x11-misc/rofi gui-apps/matugen gui-apps/awww media-sound/cava gui-apps/swayosd sys-process/btop media-sound/playerctl app-misc/brightnessctl app-misc/cliphist gui-apps/grim gui-apps/slurp app-editors/neovim"
    EXTRA="net-misc/networkmanager net-wireless/bluez gui-apps/wl-clipboard app-text/tesseract x11-libs/libnotify media-video/ffmpeg media-gfx/imagemagick app-misc/jq net-misc/curl" ;;
  *) joke; echo "Unsupported distro: $ID (openSUSE needs Tumbleweed)"; exit 1 ;;
esac

banner
joke
case " $ID ${ID_LIKE:-} " in
  *" debian "*) printf '\n %sDebian, Ubuntu and Kali notice:%s some packages will not be supported.\n Please make sure the packages are installed properly.\n\n' "$Y" "$N" ;;
  *" gentoo "*) printf '\n %sGentoo:%s everything compiles from source, so this takes a long time.\n This will set USE flags, enable the GURU overlay and allow its testing packages.\n\n' "$Y" "$N" ;;
esac
confirm "Install Tinted?" || exit 0
sudo -v
( while sleep 50; do sudo -n true 2>/dev/null || exit; done ) & KEEP=$!
# Build on the real disk, not /tmp. On Arch, /tmp lives in RAM and is small,
# so compiling there fails with "Disk quota exceeded".
mkdir -p "$HOME/.cache"
WORK=$(mktemp -d "$HOME/.cache/tinted-build.XXXXXX")
# Compiler temp files go to the same place
export TMPDIR="$WORK"
trap 'printf "\e[?25h"; kill $KEEP 2>/dev/null || true; rm -rf "$WORK"' EXIT

gentoo_prep() {
  local arch; arch=$(portageq envvar ARCH) || return 1
  for f in package.use package.accept_keywords; do
    [[ -e /etc/portage/$f && ! -d /etc/portage/$f ]] && { sudo mv "/etc/portage/$f" "/etc/portage/$f.old" && sudo mkdir "/etc/portage/$f" && sudo mv "/etc/portage/$f.old" "/etc/portage/$f/00-old" || return 1; }
    sudo mkdir -p "/etc/portage/$f" || return 1
  done
  printf '%s\n' 'dev-qt/qtbase dbus gui widgets opengl wayland' 'dev-qt/qtdeclarative opengl' 'dev-qt/qtwebengine qml' 'media-video/pipewire sound-server' |
    sudo tee /etc/portage/package.use/tinted >/dev/null &&
  echo "*/*::guru ~$arch" | sudo tee /etc/portage/package.accept_keywords/tinted >/dev/null &&
  sudo emerge --noreplace --ask=n app-eselect/eselect-repository dev-vcs/git &&
  { portageq get_repo_path / guru >/dev/null 2>&1 || sudo eselect repository enable guru; } &&
  sudo emaint sync -r guru &&
  sudo emerge --update --newuse --ask=n dev-qt/qtbase
}

section "1/5  Packages"
step "Preparing repositories" $PREP || die
# Quickshell needs Qt 6.6 or newer; stop early on old Debian, Ubuntu or Kali
if command -v apt-cache >/dev/null; then
  qt=$(apt-cache policy qt6-base-dev 2>/dev/null | awk '/Candidate:/{print $2}')
  if [[ -n $qt ]] && dpkg --compare-versions "$qt" lt 6.6; then
    printf '\n %sThis release has Qt %s. Tinted needs Qt 6.6 or newer.%s\n' "$R" "$qt" "$N"; exit 1
  fi
fi
[[ $ID == ubuntu ]] && EXTRA=${EXTRA/firefox-esr/firefox}
step "Build tools" add $BUILD || die
# Extras used by config/fish
if [[ $ID == gentoo || " ${ID_LIKE:-} " == *" gentoo "* ]]; then
  EXTRA="$EXTRA app-misc/fastfetch app-shells/starship sys-apps/lsd"
else
  EXTRA="$EXTRA fastfetch starship lsd"
fi
PKGS=($RUN $EXTRA) n=0
for p in "${PKGS[@]}"; do
  n=$((n + 1))
  step "($n/${#PKGS[@]}) $p" add "$p" || MISSING+=("$p")
done

section "2/5  Quickshell"
step "Downloading source" git clone https://github.com/quickshell-mirror/quickshell.git "$WORK/qs" || die
step "Applying WebEngine fix" git -C "$WORK/qs" checkout -q "$QS_COMMIT" || die
step "Patching" git -C "$WORK/qs" apply "$REPO/patches/webengine-argv.patch" || die
step "Configuring" cmake -S "$WORK/qs" -B "$WORK/build" -GNinja -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$HOME/.local" -DCRASH_HANDLER=OFF -DNO_PCH=ON -DDISTRIBUTOR="Tinted installer" || die
# (NO_PCH=ON above skips precompiled headers, which take a lot of disk and memory)

# Each C++ compile job can need about 2 GB. Too many at once and Linux kills
# the compiler ("Killed signal terminated program cc1plus").
# So: one job per 2 GB of free RAM + swap, at least 1, at most one per CPU core.
JOBS=$(awk '/^(MemAvailable|SwapFree):/{kb+=$2} END{print int(kb/2097152)}' /proc/meminfo)
CORES=$(nproc)
(( JOBS > CORES )) && JOBS=$CORES
(( JOBS < 1 )) && JOBS=1
step_logo "Compiling (be patient)" cmake --build "$WORK/build" --parallel "$JOBS" || die
step "Installing qs" cmake --install "$WORK/build" || die

section "3/5  Configs"
BACKUP="$HOME/.config-backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$HOME/.config/cava" "$BACKUP"
copy_one() {
  local src=$1 dst="$HOME/.config/${1##*/}"
  if [[ -e $dst ]]; then cp -a "$dst" "$BACKUP/" || return 1; fi
  mkdir -p "$dst" && cp -a "$src/." "$dst/" || return 1
  grep -rlIF /home/mello "$dst" | xargs -r -d '\n' sed -i "s|/home/mello|$HOME|g" || true
}
for src in "$REPO"/config/*; do step "${src##*/}" copy_one "$src" || die; done

section "4/5  JetBrains Mono"
font() {
  local dir="$HOME/.local/share/fonts/JetBrainsMono"
  mkdir -p "$dir" "$HOME/.config/fontconfig/conf.d" "$HOME/.config/kitty" &&
  curl -fL https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz -o "$WORK/font.tar.xz" &&
  tar -xf "$WORK/font.tar.xz" -C "$dir" || return 1
  printf '%s\n' '<?xml version="1.0"?>' '<!DOCTYPE fontconfig SYSTEM "fonts.dtd">' '<fontconfig><alias binding="strong"><family>monospace</family><prefer><family>JetBrainsMono Nerd Font</family></prefer></alias></fontconfig>' >"$HOME/.config/fontconfig/conf.d/50-tinted-mono.conf"
  touch "$HOME/.config/kitty/kitty.conf"
  sed -i '/^font_family/d' "$HOME/.config/kitty/kitty.conf"
  printf '\nfont_family JetBrainsMono Nerd Font\n' >>"$HOME/.config/kitty/kitty.conf"
  fc-cache -f
}
step "Installing and setting as default" font || MISSING+=("JetBrainsMono-Nerd-Font")

# Optional: gtk-livecss recolors open GTK 3/4 apps when gtk.css changes.
# It is third-party code that gets loaded into your programs, so it is off by
# default, pinned to one commit, and only set for your Hyprland session.
LIVECSS_COMMIT=62e1360a508267be73a9138fc32a11d0d9afb117
livecss() {
  local lib="$HOME/.local/lib/libgtk_livecss.so" dir="$HOME/.config/hypr" conf line
  git clone https://github.com/0x64a1-R3/gtk-livecss.git "$WORK/livecss" &&
  git -C "$WORK/livecss" checkout -q "$LIVECSS_COMMIT" &&
  cmake -S "$WORK/livecss" -B "$WORK/livecss-build" -GNinja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$HOME/.local" -DCMAKE_INSTALL_LIBDIR=lib &&
  cmake --build "$WORK/livecss-build" &&
  cmake --install "$WORK/livecss-build" || return 1
  if [[ -f $dir/hyprland.lua ]]; then
    conf="$dir/hyprland.lua" line="hl.env(\"LD_PRELOAD\", \"$lib\")"
  elif [[ -f $dir/hyprland.conf ]]; then
    conf="$dir/hyprland.conf" line="env = LD_PRELOAD,$lib"
  else
    echo "No Hyprland config found"; return 1
  fi
  grep -qF libgtk_livecss "$conf" || printf '\n%s\n' "$line" >>"$conf"
}
if confirm "Add live GTK colors (gtk-livecss, third-party, optional)?"; then
  step "gtk-livecss" livecss || MISSING+=("gtk-livecss")
fi

section "5/5  Services"
enable() {
  if [[ -d /run/systemd/system ]]; then sudo systemctl enable "$1"
  elif command -v dinitctl >/dev/null; then sudo dinitctl enable "$([[ $1 == bluetooth ]] && echo bluetoothd || echo "$1")"
  elif command -v rc-update >/dev/null; then sudo rc-update add "$1" default
  else return 1; fi
}
step "Bluetooth" enable bluetooth || MISSING+=("enable:bluetooth")
step "NetworkManager" enable NetworkManager || MISSING+=("enable:NetworkManager")

# Make fish the default shell (its settings come from config/fish)
fish_default() {
  local sh; sh=$(command -v fish) || return 1
  grep -qxF "$sh" /etc/shells || echo "$sh" | sudo tee -a /etc/shells >/dev/null || return 1
  sudo chsh -s "$sh" "$(id -un)"
}
step "Fish as default shell" fish_default || MISSING+=("fish-default-shell")

section "Check"
export PATH="$HOME/.local/bin:$PATH"
for c in Hyprland fish qs matugen kitty rofi awww cava wl-copy grim slurp; do
  if command -v "$c" >/dev/null; then printf '   %s✓%s %s\n' "$G" "$N" "$c"
  else printf '   %s✗%s %s\n' "$R" "$N" "$c"; MISSING+=("$c"); fi
done
printf '\n %sDone.%s Backup: %s\n' "$B" "$N" "$BACKUP"
if ((${#MISSING[@]})); then printf ' %sFix these yourself:%s %s\n' "$Y" "$N" "${MISSING[*]}"; fi
printf ' Reboot, then log into Hyprland.\n\n'
