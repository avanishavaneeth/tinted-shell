#!/usr/bin/env bash
# Tinted installer (GPL-3.0). Run as your normal user from the repo folder:
#   ./install.sh
# See what it would do, without changing anything:  ./install.sh --dry-run
# Rebuild Quickshell even if it is already installed:  FORCE_QS=1 ./install.sh
set -euo pipefail
REPO=$(cd "$(dirname "$0")" && pwd)
QS_COMMIT=9b0f339b19057f4731bf3b48293307d7ef241671
[[ $EUID -ne 0 ]] || { echo "Do not run as root. Run ./install.sh as your normal user."; exit 1; }
. /etc/os-release
MISSING=()   # packages or tools that did not install
BROKEN=()    # installed, but damaged or with broken dependencies
PREP=true WORK="" KEEP="" PID="" WANT_LIVECSS=0
DRY=0; [[ ${1:-} == --dry-run ]] && DRY=1
LOG="$HOME/tinted-install.log"; ((DRY)) && LOG=/dev/null
: >"$LOG"
STAMP="$HOME/.local/share/tinted/quickshell-commit"
STARTED=$SECONDS

# ───────────────────────── Look and feel ─────────────────────────
B=$'\e[1m' D=$'\e[2m' G=$'\e[32m' Y=$'\e[33m' R=$'\e[31m' A=$'\e[34m' N=$'\e[0m'
cols()  { tput cols 2>/dev/null || echo 80; }
took()  { local s=$((SECONDS - $1)); printf '%dm%02ds' $((s / 60)) $((s % 60)); }
say()   { printf '   %s\n' "$*"; }
ok()    { printf '   %s✓%s %s\n' "$G" "$N" "$*"; }
warn()  { printf '   %s!%s %s\n' "$Y" "$N" "$*"; }
bad()   { printf '   %s✗%s %s\n' "$R" "$N" "$*"; }
hint()  { printf '   %s› %s%s\n' "$D" "$*" "$N"; }
section() { printf '\n %s%s%s\n' "$B" "$1" "$N"; }
confirm() { local a; read -rp "   $1 [y/N] " a || return 1; [[ $a == [yY]* ]]; }

banner() { printf '\n %s●%s %sTinted%s  %s%s%s\n' "$A" "$N" "$B" "$N" "$D" "${PRETTY_NAME:-$ID}" "$N"; }

# ───────────────────────── Running steps ─────────────────────────
# Loading bar. Ninja writes [done/total] to the log while compiling.
progress() {
  local now done_n total full bar empty
  now=$(tail -c +"$1" "$LOG" | grep -ao '^\[[0-9]*/[0-9]*\]' | tail -n 1 | tr -d '[]') || return 0
  [[ -n $now ]] || return 0
  done_n=${now%/*} total=${now#*/}
  (( total > 0 )) || return 0
  full=$((done_n * 20 / total))
  printf -v bar '%*s' "$full" ''; printf -v empty '%*s' $((20 - full)) ''
  printf '[%s%s] %d%% (%s)' "${bar// /█}" "${empty// /░}" $((done_n * 100 / total)) "$now"
}
# The newest line of output, so you can see it is not stuck
activity() { tail -c +"$1" "$LOG" | tail -n 1 | tr -cd '[:print:]' | cut -c1-$(($(cols) - 8)) || true; }

# step "label" command... : one line with a spinner; the output goes to the log
step() {
  local label=$1 spin='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏' i=0 from t=$SECONDS text rc=0
  shift
  from=$(($(wc -c <"$LOG") + 1))
  printf '\n=== %s ===\n' "$label" >>"$LOG"
  "$@" </dev/null >>"$LOG" 2>&1 & PID=$!
  while [[ -t 1 ]] && kill -0 "$PID" 2>/dev/null; do
    text="$label $(progress "$from") $(took "$t")"
    printf '\r\e[K   %s%s%s %s' "$A" "${spin:i%10:1}" "$N" "${text:0:$(($(cols) - 8))}"
    i=$((i + 1)); sleep 0.12
  done
  wait "$PID" || rc=$?
  PID=""
  printf '\r\e[K'
  if ((rc == 0)); then ok "$label ${D}$(took "$t")${N}"; else bad "$label"; fi
  return "$rc"
}
# retry command... : three tries, for downloads
retry() { local n; for n in 1 2 3; do "$@" && return 0; echo "Try $n failed"; sleep $((n * 3)); done; return 1; }

# Explain the most common failures in plain words
explain() {
  local t; t=$(tail -n 60 "$LOG")
  case $t in
    *"Killed signal"*|*"out of memory"*) hint "Ran out of memory. Give the machine more RAM or add swap, then run again." ;;
    *"quota exceeded"*|*"No space left"*) hint "Disk is full. Free some space (check with: df -h ~), then run again." ;;
    *"Could not resolve"*|*"Failed to connect"*|*"Connection timed out"*) hint "Network problem. Check your internet, then run again." ;;
    *"unable to lock database"*) hint "Another package manager is running. Close it, then run again." ;;
    *"invalid or corrupted package"*|*"signature"*) hint "Package keys look old. On Arch: sudo pacman -Sy archlinux-keyring" ;;
    *) hint "Read the full log: less $LOG" ;;
  esac
}
die() {
  printf '\n %s%sStopped.%s Last lines of the log:\n\n' "$B" "$R" "$N"
  tail -n 15 "$LOG"; printf '\n'; explain
  hint "It is safe to run ./install.sh again."
  exit 1
}
kill_tree() {
  local c
  for c in $(pgrep -P "$1" 2>/dev/null); do kill_tree "$c"; done
  kill "$1" 2>/dev/null || true
}
cleanup() {
  printf '\e[?25h'
  [[ -z $PID ]] || kill_tree "$PID"
  [[ -z $KEEP ]] || kill "$KEEP" 2>/dev/null || true
  [[ -z $WORK ]] || rm -rf "$WORK"
}
trap cleanup EXIT
trap 'printf "\n\n   Cancelled. Nothing else will run.\n"; exit 130' INT TERM

# ───────────────────────── Packages ─────────────────────────
pkg_ok() {
  if command -v pacman >/dev/null; then pacman -T "$1" >/dev/null 2>&1
  elif command -v dpkg-query >/dev/null; then dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'ok installed'
  elif command -v portageq >/dev/null; then portageq has_version / "$1"
  else rpm -q --whatprovides "$1" >/dev/null 2>&1; fi
}
add_retry() { add "$1" || { echo "Retrying $1"; sleep 2; add "$1"; } || pkg_ok "$1"; }
# Look for damaged packages and broken dependencies after installing
health() {
  local out p
  if command -v pacman >/dev/null; then
    out=$(sudo -n pacman -Dk 2>&1) || { echo "$out"; BROKEN+=("dependency-database"); }
    for p in $RUN $EXTRA; do
      pacman -Qq "$p" >/dev/null 2>&1 || continue
      out=$(sudo -n pacman -Qkq "$p" 2>&1) || { echo "$out"; BROKEN+=("$p"); }
    done
  elif command -v apt-get >/dev/null; then
    out=$(sudo -n apt-get check 2>&1) || { echo "$out"; BROKEN+=("apt-dependencies"); }
    out=$(dpkg --audit 2>&1) || true
    [[ -z $out ]] || { echo "$out"; BROKEN+=("half-installed-packages"); }
  elif command -v dnf >/dev/null; then
    out=$(sudo -n dnf check 2>&1) || { echo "$out"; BROKEN+=("dnf-dependencies"); }
  elif command -v zypper >/dev/null; then
    out=$(sudo -n zypper --non-interactive verify --dry-run 2>&1) || true
    echo "$out"
    grep -q 'are satisfied' <<<"$out" || BROKEN+=("zypper-dependencies")
  else
    return 2
  fi
}

fedora_prep() {
  sudo dnf install -y dnf-plugins-core && for c in nett00n/hyprland erikreider/swayosd scottames/awww sneexy/zen-browser; do
    sudo dnf copr enable -y "$c" || return 1; done
}

RUN="fish hyprland hypridle hyprlock matugen rofi kitty cava btop playerctl brightnessctl cliphist grim slurp wf-recorder neovim awww"
case " $ID ${ID_LIKE:-} " in
  *" opensuse-tumbleweed "*)
    PREP="sudo zypper --non-interactive refresh"
    add() { sudo zypper --non-interactive install "$@"; }
    BUILD="cmake ninja gcc-c++ git pkgconf-pkg-config qt6-base-devel qt6-base-private-devel qt6-declarative-devel qt6-declarative-private-devel qt6-shadertools-devel qt6-wayland-devel spirv-tools cli11-devel wayland-devel wayland-protocols-devel libdrm-devel libgbm-devel vulkan-devel jemalloc-devel pipewire-devel pam-devel polkit-devel glib2-devel libxcb-devel"
    RUN="fish hyprland hypridle hyprlock matugen rofi kitty cava btop playerctl brightnessctl cliphist grim slurp wf-recorder neovim awww SwayOSD kvantum-qt6 qt5ct qt6ct"
    EXTRA="flatpak NetworkManager bluez pipewire wireplumber wl-clipboard tesseract-ocr libnotify-tools nautilus ffmpeg ImageMagick jq curl xdg-utils zenity upower qt6-webengine-imports qt6-declarative-imports" ;;
  *" fedora "*)
    PREP=fedora_prep
    add() { sudo dnf install -y "$@"; }
    BUILD="cmake ninja-build gcc-c++ git pkgconf-pkg-config qt6-qtbase-private-devel qt6-qtdeclarative-devel qt6-qtshadertools-devel qt6-qtwayland-devel spirv-tools cli11-devel wayland-devel wayland-protocols-devel libdrm-devel mesa-libgbm-devel vulkan-headers jemalloc-devel pipewire-devel pam-devel polkit-devel glib2-devel libxcb-devel qt6-qtwebengine qt6-qtsvg"
    RUN="$RUN swayosd kvantum qt5ct qt6ct"
    EXTRA="NetworkManager bluez pipewire pipewire-utils pipewire-pulseaudio wireplumber pulseaudio-utils wl-clipboard tesseract tesseract-langpack-eng libnotify kde-connect nautilus yazi ffmpeg-free ImageMagick jq curl xdg-utils zenity upower lm_sensors hyprpolkitagent hyprsunset xdg-desktop-portal-hyprland python3-pillow python3-numpy rsms-inter-fonts zen-browser" ;;
  *" artix "*)
    add() { sudo pacman -S --needed --noconfirm "$@"; }
    PREP="sudo pacman -Syu --noconfirm"
    BUILD="base-devel cmake ninja git qt6-base qt6-declarative qt6-wayland qt6-svg qt6-shadertools qt6-webengine spirv-tools cli11 wayland wayland-protocols libdrm mesa vulkan-headers jemalloc libpipewire pam polkit glib2 libxcb"
    RUN="$RUN swayosd kvantum qt5ct qt6ct"
    EXTRA="networkmanager bluez bluez-utils pipewire pipewire-pulse wireplumber libpulse wl-clipboard tesseract tesseract-data-eng libnotify kdeconnect nautilus yazi ffmpeg imagemagick jq curl xdg-utils zenity upower lm_sensors hyprpolkitagent hyprsunset xdg-desktop-portal-hyprland python-pillow python-numpy inter-font flatpak"
    INIT=openrc; command -v dinitctl >/dev/null && INIT=dinit
    EXTRA="$EXTRA bluez-$INIT networkmanager-$INIT" ;;
  *" arch "*)
    add() { sudo pacman -S --needed --noconfirm "$@"; }
    PREP="sudo pacman -Syu --noconfirm"
    BUILD="base-devel cmake ninja git qt6-base qt6-declarative qt6-wayland qt6-svg qt6-shadertools qt6-webengine spirv-tools cli11 wayland wayland-protocols libdrm mesa vulkan-headers jemalloc libpipewire pam polkit glib2 libxcb"
    RUN="$RUN swayosd kvantum qt5ct qt6ct"
    EXTRA="networkmanager bluez bluez-utils pipewire pipewire-pulse wireplumber libpulse wl-clipboard tesseract tesseract-data-eng libnotify kdeconnect nautilus yazi ffmpeg imagemagick jq curl xdg-utils zenity upower lm_sensors hyprpolkitagent hyprsunset xdg-desktop-portal-hyprland python-pillow python-numpy inter-font power-profiles-daemon flatpak" ;;
  *" debian "*)
    PREP="sudo apt-get update"
    add() { sudo apt-get install -y "$@"; }
    BUILD="build-essential cmake ninja-build git pkg-config qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-declarative-private-dev qt6-shadertools-dev qt6-wayland-dev qt6-wayland-private-dev spirv-tools libcli11-dev libwayland-dev wayland-protocols libdrm-dev libgbm-dev libvulkan-dev libjemalloc-dev libpipewire-0.3-dev libpam0g-dev libpolkit-agent-1-dev libglib2.0-dev libxcb1-dev qml6-module-qtwebengine qt6-svg-plugins"
    RUN="$RUN sway-osd qt-style-kvantum qt5ct qt6ct"
    EXTRA="network-manager bluez pipewire pipewire-pulse pipewire-bin wireplumber pulseaudio-utils wl-clipboard tesseract-ocr libnotify-bin kdeconnect nautilus ffmpeg imagemagick jq curl xdg-utils zenity upower lm-sensors hyprpolkitagent hyprsunset xdg-desktop-portal-hyprland python3-pil python3-numpy fonts-inter power-profiles-daemon flatpak qml6-module-qtquick-controls qml6-module-qtquick-layouts qml6-module-qtquick-dialogs qml6-module-qtquick-effects qml6-module-qtquick-shapes qml6-module-qt-labs-folderlistmodel" ;;
  *" gentoo "*)
    PREP=gentoo_prep
    add() { sudo emerge --noreplace --ask=n "$@"; }
    BUILD="dev-build/cmake dev-build/ninja dev-vcs/git virtual/pkgconfig dev-qt/qtbase dev-qt/qtdeclarative dev-qt/qtshadertools dev-qt/qtwayland dev-qt/qtsvg dev-qt/qtwebengine dev-util/spirv-tools dev-cpp/cli11 dev-libs/wayland dev-libs/wayland-protocols x11-libs/libdrm media-libs/mesa dev-util/vulkan-headers dev-libs/jemalloc media-video/pipewire sys-libs/pam sys-auth/polkit dev-libs/glib x11-libs/libxcb"
    RUN="app-shells/fish gui-wm/hyprland gui-apps/hypridle gui-apps/hyprlock x11-terms/kitty x11-misc/rofi gui-apps/matugen gui-apps/awww media-sound/cava gui-apps/swayosd sys-process/btop media-sound/playerctl app-misc/brightnessctl app-misc/cliphist gui-apps/grim gui-apps/slurp gui-apps/wf-recorder app-editors/neovim"
    EXTRA="sys-apps/flatpak net-misc/networkmanager net-wireless/bluez gui-apps/wl-clipboard app-text/tesseract x11-libs/libnotify media-video/ffmpeg media-gfx/imagemagick app-misc/jq net-misc/curl" ;;
  *) echo "Unsupported distro: $ID (openSUSE needs Tumbleweed)"; exit 1 ;;
esac

# ───────────────────────── Start ─────────────────────────
banner
if ((DRY)); then
  section "Dry run: nothing is installed or changed"
  say "Packages:"; echo "$BUILD $RUN $EXTRA" | fold -s -w $(($(cols) - 6)) | sed 's/^/     /'
  say "Replaced in ~/.config (old copies are backed up):"
  for src in "$REPO"/config/*; do say "  ${src##*/}$([[ -e $HOME/.config/${src##*/} ]] && echo '   (you have one)')"; done
  say "Scripts for ~/.local/bin: $(find "$REPO/local/bin" -type f 2>/dev/null | wc -l)"
  say "Wallpapers for ~/Pictures/wallpapers: $(find "$REPO/wallpapers" -type f 2>/dev/null | wc -l)"
  say "Also: enables Bluetooth and NetworkManager, makes Fish your shell, builds Quickshell."
  exit 0
fi

section "Before we start"
[[ -d $REPO/config && -f $REPO/patches/webengine-argv.patch ]] ||
  { bad "config/ or patches/ is missing. Run this from a full copy of the repo."; exit 1; }
ok "Repo files found"
if command -v curl >/dev/null; then
  curl -fsI --max-time 15 https://github.com >/dev/null 2>&1 ||
    { bad "Cannot reach github.com. Check your internet."; exit 1; }
  ok "Internet works"
fi
if [[ -e /var/lib/pacman/db.lck ]]; then
  bad "pacman is locked. Close other installs. If none is running: sudo rm /var/lib/pacman/db.lck"; exit 1
fi
FREE=$(df -Pk "$HOME" | awk 'NR==2{print int($4/1048576)}')
if ((FREE < 8)); then
  warn "Only ${FREE} GB free. About 8 GB is a safer amount."
  confirm "Continue anyway?" || exit 0
else ok "${FREE} GB free disk space"; fi

case " $ID ${ID_LIKE:-} " in
  *" debian "*) warn "Debian, Ubuntu, Kali: some packages may not exist. They will be listed at the end." ;;
  *" gentoo "*) warn "Gentoo compiles everything, so this can take hours. Plug in and get comfortable."
                warn "This will set USE flags, enable the GURU overlay and allow its testing packages." ;;
  *" arch "*|*" artix "*) warn "Your whole system gets updated first (pacman -Syu)." ;;
esac
hint "Quickshell is compiled from source. It can take a long while on 1 or 2 cores."
hint "Your old configs are backed up. Fish becomes your default shell."
printf '\n'
confirm "Install Tinted?" || exit 0
confirm "Add live GTK colors (gtk-livecss, third-party code, optional)?" && WANT_LIVECSS=1
sudo -v || { bad "sudo is needed to install packages."; exit 1; }
( while sleep 50; do sudo -n true 2>/dev/null || exit; done ) >/dev/null 2>&1 & KEEP=$!
# Build on the real disk, not /tmp, which is often small and held in RAM
mkdir -p "$HOME/.cache"
WORK=$(mktemp -d "$HOME/.cache/tinted-build.XXXXXX")
export TMPDIR="$WORK"
say "Questions done. You can leave it running now."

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
    bad "This release has Qt $qt. Tinted needs Qt 6.6 or newer."; exit 1
  fi
fi
if ! step "Build tools" add $BUILD; then
  warn "Checking build tools one by one to find the broken one"
  FAILED=()
  for p in $BUILD; do step "$p" add_retry "$p" || FAILED+=("$p"); done
  ((${#FAILED[@]} == 0)) || { bad "Cannot install: ${FAILED[*]}"; die; }
fi

# Extras used by config/fish
if [[ $ID == gentoo || " ${ID_LIKE:-} " == *" gentoo "* ]]; then
  EXTRA="$EXTRA app-misc/fastfetch app-shells/starship sys-apps/lsd"
else
  EXTRA="$EXTRA fastfetch starship lsd"
fi
PKGS=($RUN $EXTRA) n=0
for p in "${PKGS[@]}"; do
  n=$((n + 1))
  printf '\r\e[K   %s%d/%d%s %s' "$A" "$n" "${#PKGS[@]}" "$N" "$p"
  add_retry "$p" </dev/null >>"$LOG" 2>&1 || MISSING+=("$p")
done
printf '\r\e[K'; ok "${#PKGS[@]} packages checked"

section "2/5  Quickshell"
export PATH="$HOME/.local/bin:$PATH"
compile() {
  local jobs cores
  # About 2 GB of free RAM + swap per compile job, at least 1, at most one per core
  jobs=$(awk '/^(MemAvailable|SwapFree):/{kb+=$2} END{print int(kb/2097152)}' /proc/meminfo)
  cores=$(nproc)
  if ((jobs > cores)); then jobs=$cores; fi
  if ((jobs < 1)); then jobs=1; fi
  echo "Compiling with $jobs job(s)"
  cmake --build "$WORK/build" --parallel "$jobs"
}
fetch_qs() { rm -rf "$WORK/qs"; git clone https://github.com/quickshell-mirror/quickshell.git "$WORK/qs"; }
if [[ -z ${FORCE_QS:-} && -f $STAMP && $(<"$STAMP") == "$QS_COMMIT" ]] && qs --version >/dev/null 2>&1; then
  ok "Already built, skipping (FORCE_QS=1 to rebuild)"
else
  step "Downloading source" retry fetch_qs || die
  step "Selecting the tested version" git -C "$WORK/qs" checkout -q "$QS_COMMIT" || die
  step "Applying WebEngine fix" git -C "$WORK/qs" apply "$REPO/patches/webengine-argv.patch" || die
  # NO_PCH=ON skips precompiled headers, which take a lot of disk and memory
  step "Configuring" cmake -S "$WORK/qs" -B "$WORK/build" -GNinja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$HOME/.local" -DCRASH_HANDLER=OFF -DNO_PCH=ON -DDISTRIBUTOR="Tinted installer" || die
  hint "This is the long part. The bar counts files, so some steps look slow."
  if ! step "Compiling" compile; then
    warn "Compile failed. Trying once more, one file at a time."
    step "Compiling (careful mode)" cmake --build "$WORK/build" --parallel 1 || die
  fi
  step "Installing qs" cmake --install "$WORK/build" || die
  mkdir -p "${STAMP%/*}" && echo "$QS_COMMIT" >"$STAMP"
fi

section "3/5  Configs"
BACKUP="$HOME/.config-backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$HOME/.config/cava" "$BACKUP"
copy_one() {
  local src=$1 dst="$HOME/.config/${1##*/}" f
  if [[ -e $dst ]]; then cp -a "$dst" "$BACKUP/" || return 1; fi
  if [[ -d $src ]]; then
    mkdir -p "$dst" && cp -a "$src/." "$dst/" || return 1
    # make sure every file really arrived
    while IFS= read -r -d '' f; do
      [[ -e $dst/${f#"$src"/} ]] || { echo "Missing after copy: $dst/${f#"$src"/}"; return 1; }
    done < <(find "$src" -type f -print0)
  else
    cp -a "$src" "$dst" || return 1
  fi
  grep -rlIF /home/mello "$dst" | xargs -r -d '\n' sed -i "s|/home/mello|$HOME|g" || true
}
for src in "$REPO"/config/*; do step "${src##*/}" copy_one "$src" || die; done
ok "Old configs saved in $BACKUP"

# Your own scripts: repo/local/bin -> ~/.local/bin (nothing else in ~/.local is copied)
local_bin() {
  local f dst
  mkdir -p "$HOME/.local/bin" "$BACKUP/local-bin" || return 1
  for f in "$REPO"/local/bin/*; do
    [[ -f $f ]] || continue
    case "${f##*/}" in tldr|shtab|wsdump) continue ;; esac    # installed with pipx below
    dst="$HOME/.local/bin/${f##*/}"
    if [[ -e $dst ]]; then cp -a "$dst" "$BACKUP/local-bin/" || return 1; fi
    install -m 755 "$f" "$dst" || return 1
    if grep -Iq /home/mello "$dst"; then sed -i "s|/home/mello|$HOME|g" "$dst"; fi
  done
}
if [[ -d $REPO/local/bin ]]; then step "Local scripts" local_bin || die; fi

# Wallpapers: added next to yours, never overwriting a file with the same name
wallpapers() {
  local f dir="$HOME/Pictures/wallpapers"
  mkdir -p "$dir" || return 1
  for f in "$REPO"/wallpapers/*; do
    [[ -f $f && ! -e $dir/${f##*/} ]] || continue
    cp -- "$f" "$dir/" || return 1
  done
}
if [[ -d $REPO/wallpapers ]]; then step "Wallpapers" wallpapers || warn "Wallpapers were not copied"; fi

section "4/5  Extras"
# Python command line tools, each in its own environment (pipx puts them in ~/.local/bin)
python_tools() {
  command -v pipx >/dev/null || add pipx || add python-pipx || add python3-pipx || add dev-python/pipx || return 1
  local pair cmd pkg rc=0
  for pair in tldr:tldr shtab:shtab wsdump:websocket-client; do
    cmd=${pair%:*} pkg=${pair#*:}
    [[ -x $HOME/.local/bin/$cmd ]] && "$HOME/.local/bin/$cmd" --help >/dev/null 2>&1 && continue
    retry pipx install --force "$pkg" || rc=1
  done
  return $rc
}
step "tldr, shtab, wsdump" python_tools || MISSING+=("python-tools")
if command -v tldr >/dev/null; then step "tldr pages" tldr --update || warn "Run 'tldr --update' later"; fi
# Zen is the browser (SUPER+F runs "zen-browser"). Fedora gets it above; elsewhere use Flathub.
zen() {
  if ! command -v zen-browser >/dev/null; then
    sudo -n flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo &&
    retry sudo -n flatpak install -y --noninteractive flathub app.zen_browser.zen || return 1
    mkdir -p "$HOME/.local/bin"
    printf '#!/bin/sh\nexec flatpak run app.zen_browser.zen "$@"\n' >"$HOME/.local/bin/zen-browser"
    chmod +x "$HOME/.local/bin/zen-browser"
  fi
  local d
  for d in zen.desktop zen-browser.desktop app.zen_browser.zen.desktop; do
    if [[ -f /usr/share/applications/$d || -f /var/lib/flatpak/exports/share/applications/$d ]]; then
      xdg-settings set default-web-browser "$d" || true   # needs a desktop session; harmless if not
      return 0
    fi
  done
}
step "Zen Browser" zen || MISSING+=("zen-browser")
# your wallpaper sync script (the lock screen reads what it writes)
if [[ -x $HOME/.local/bin/wallpaper-sync ]]; then ok "wallpaper-sync"
else warn "wallpaper-sync is missing. Add it with ./collect.sh"; MISSING+=("wallpaper-sync"); fi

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
if ((WANT_LIVECSS)); then step "gtk-livecss" livecss || MISSING+=("gtk-livecss"); fi

section "5/5  Services and shell"
enable() {
  if [[ -d /run/systemd/system ]]; then sudo -n systemctl enable "$1"
  elif command -v dinitctl >/dev/null; then sudo -n dinitctl enable "$([[ $1 == bluetooth ]] && echo bluetoothd || echo "$1")"
  elif command -v rc-update >/dev/null; then sudo -n rc-update add "$1" default
  else return 1; fi
}
step "Bluetooth" enable bluetooth || MISSING+=("enable:bluetooth")
step "NetworkManager" enable NetworkManager || MISSING+=("enable:NetworkManager")
# Make fish the default shell (its settings come from config/fish)
fish_default() {
  local sh; sh=$(command -v fish) || return 1
  grep -qxF "$sh" /etc/shells || echo "$sh" | sudo -n tee -a /etc/shells >/dev/null || return 1
  sudo -n chsh -s "$sh" "$(id -un)"
}
step "Fish as default shell" fish_default || MISSING+=("fish-default-shell")

section "Final check"
hrc=0
health >>"$LOG" 2>&1 || hrc=$?
if ((hrc == 2)); then warn "Package health check is not available on this distro"
elif ((${#BROKEN[@]})); then bad "Broken packages: ${BROKEN[*]}"
else ok "No broken packages found"; fi
for c in Hyprland fish qs matugen kitty rofi awww cava wl-copy grim slurp; do
  if command -v "$c" >/dev/null; then ok "$c"; else bad "$c"; MISSING+=("$c"); fi
done
if command -v qs >/dev/null && ! qs --version >>"$LOG" 2>&1; then
  bad "qs is installed but does not start"; BROKEN+=("quickshell")
fi

if ((${#MISSING[@]} + ${#BROKEN[@]} == 0)); then
  printf '\n %s%s✓ All done%s in %s.\n' "$B" "$G" "$N" "$(took "$STARTED")"
else
  printf '\n %s%sFinished with problems%s in %s.\n' "$B" "$Y" "$N" "$(took "$STARTED")"
  ((${#MISSING[@]} == 0)) || warn "Not installed: ${MISSING[*]}"
  ((${#BROKEN[@]} == 0)) || warn "Broken: ${BROKEN[*]}"
  hint "Details are in $LOG. Fix those, then run ./install.sh again."
fi
say "Backup: $BACKUP"
say "Reboot, then log into Hyprland."
printf '\n'
