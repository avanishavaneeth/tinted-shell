#!/usr/bin/env bash
# wallpaper-next.sh — Hyprland + awww (+ mpvpaper for video)
# Usage: wallpaper-next.sh [IMAGE|FOLDER|--next|--prev|--random|--restore] [#colour] [dark|accent|light]
set -uo pipefail

state="$HOME/.local/state/hypr-wallpaper"
cache="$HOME/.cache/wallpaper"
walls="$HOME/Pictures/wallpapers"
qs="$HOME/.config/quickshell"
mkdir -p "$state" "$cache"

have() { command -v "$1" >/dev/null 2>&1; }
err() {
  echo "wallpaper-next: $*" >&2
  have notify-send && notify-send "Wallpaper" "$*" 2>/dev/null
  return 0
}

[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] || { err "only runs under Hyprland"; exit 1; }
have awww && have awww-daemon || { err "awww is not installed"; exit 1; }
have flock || { err "flock is missing (util-linux)"; exit 1; }

# One wallpaper change at a time. Children that stay alive must not inherit fd 9.
exec 9>"$state/apply.lock"
flock 9

pkill -x '\.?(swaybg|hyprpaper|wpaperd|swww-daemon)(-wrap.*)?' 2>/dev/null

is_video() {
  case "${1,,}" in *.mp4|*.webm|*.mkv|*.avi|*.mov) return 0 ;; *) return 1 ;; esac
}

list_media() { # sorted, follows symlinks (needed for Nix / stow setups)
  local v=()
  have mpvpaper && v=(-o -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv')
  find -L "$1" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \
    -o -iname '*.webp' -o -iname '*.gif' -o -iname '*.bmp' -o -iname '*.tif' -o -iname '*.tiff' \
    "${v[@]}" \) 2>/dev/null | LC_ALL=C sort
}

current="$(cat "$state/current" 2>/dev/null)"
restore=0
img=""
arg="${1:---next}"
case "$arg" in
  --restore)
    restore=1
    img="$current"
    [ -f "$img" ] || img="$(list_media "$walls" | shuf -n 1)"
    ;;
  --random) img="$(list_media "$walls" | grep -vxF -- "$current" | shuf -n 1)"
    [ -n "$img" ] || img="$current" ;;
  --next|--prev)
    mapfile -t all < <(list_media "$walls")
    n=${#all[@]}
    if [ "$n" -gt 0 ]; then
      i=-1
      for k in "${!all[@]}"; do [ "${all[$k]}" = "$current" ] && i=$k; done
      if [ "$arg" = --next ]; then i=$(( (i + 1) % n ))
      elif [ "$i" -lt 0 ]; then i=$(( n - 1 ))
      else i=$(( (i - 1 + n) % n )); fi
      img="${all[$i]}"
    fi
    ;;
  -*) err "unknown option $arg"; exit 2 ;;
  *)
    if [ -d "$arg" ]; then img="$(list_media "$arg" | shuf -n 1)"; else img="$arg"; fi
    ;;
esac
[ -n "$img" ] && [ -f "$img" ] || { err "no wallpaper found: ${img:-$walls}"; exit 1; }
img="$(realpath -s -- "$img")"

# Transition settings written by the Settings panel
read -r t_mode t_type t_dur t_fps < <(python3 - "$state/transition.json" <<'PY' 2>/dev/null || echo "cycle - 1.2 60"
import json, sys
try: j = json.load(open(sys.argv[1]))
except Exception: j = {}
ok = "none simple fade left right top bottom wipe wave grow center any outer random".split()
t = str(j.get("type") or "").strip().lower()
def num(k, d, lo, hi):
    try: return min(hi, max(lo, float(j.get(k, d))))
    except Exception: return d
print("random" if j.get("mode") == "random" else "cycle", t if t in ok else "-",
      num("duration", 1.2, 0.1, 10), int(num("fps", 60, 1, 255)))
PY
)
types=(fade wipe grow outer wave center)
if [ "$restore" = 1 ]; then trans=none
elif [ -n "${AWWW_TRANSITION:-}" ]; then trans="$AWWW_TRANSITION"
elif [ "$t_type" != - ]; then trans="$t_type"
elif [ "$t_mode" = random ]; then trans="${types[RANDOM % ${#types[@]}]}"
else
  c="$(cat "$state/cycle" 2>/dev/null)"; [[ "$c" =~ ^[0-9]+$ ]] || c=0
  trans="${types[c % ${#types[@]}]}"
  echo $(( (c + 1) % ${#types[@]} )) > "$state/cycle"
fi

ensure_daemon() {
  awww query >/dev/null 2>&1 && return 0
  setsid -f awww-daemon >/dev/null 2>&1 9>&-
  for _ in {1..100}; do awww query >/dev/null 2>&1 && return 0; sleep 0.05; done
  return 1
}

set_image() { # set_image FILE TYPE
  awww img "$1" --resize crop --transition-type "$2" \
    --transition-duration "$t_dur" --transition-fps "$t_fps"
}

mpv_pids() { pgrep -x '\.?mpvpaper(-wrap.*)?' 2>/dev/null; }

ensure_daemon || { err "awww-daemon did not start"; exit 1; }

if is_video "$img"; then
  have mpvpaper || { err "video wallpapers need mpvpaper"; exit 1; }
  old="$(mpv_pids)"
  setsid -f mpvpaper -o "no-audio loop-file=inf no-osc hwdec=auto" '*' "$img" >/dev/null 2>&1 9>&-
  sleep 1 # let the new video draw before removing the old one
  [ -n "$old" ] && kill $old 2>/dev/null
  # Put the first frame underneath, so leaving the video transitions cleanly
  if have ffmpeg && ffmpeg -y -loglevel error -i "$img" -frames:v 1 "$cache/underlay.png" </dev/null; then
    set_image "$cache/underlay.png" none >/dev/null 2>&1
  fi
else
  old="$(mpv_pids)"
  [ -n "$old" ] && kill $old 2>/dev/null
  if ! set_image "$img" "$trans"; then
    sleep 0.3
    ensure_daemon && set_image "$img" none || { err "awww could not load ${img##*/}"; exit 1; }
  fi
fi

# Publish the exact source image as soon as the wallpaper backend accepts it.
# The picker uses state/current as its canonical selection; picker-last mirrors
# it so older integrations can restore the same wallpaper after a restart.
for destination in "$state/current" "$state/picker-last" "$cache/path"; do
  temporary="$destination.tmp.$$"
  printf '%s\n' "$img" > "$temporary"
  mv -f -- "$temporary" "$destination"
done
token="$$-$RANDOM"
echo "$token" > "$state/request"
flock -u 9

# ---- theme ----------------------------------------------------------------
# At login the palette is already on disk; don't regenerate it.
[ "$restore" = 1 ] && [ -s "$qs/theme.wallpaper.json" ] && exit 0

exec 8>"$state/theme.lock"
flock 8
# A newer change arrived while waiting: let that one do the theming.
[ "$(cat "$state/request" 2>/dev/null)" = "$token" ] || exit 0

have matugen || { err "matugen is not installed; theme left unchanged"; exit 0; }

source_img="$img"
if is_video "$img"; then
  source_img="$cache/underlay.png"
  [ -s "$source_img" ] || exit 0
fi

picked="$(cat "$state/scheme" 2>/dev/null)"; scheme="${picked:-scheme-vibrant}"
mode=dark; [ "${3:-}" = light ] && mode=light
# A grey wallpaper gets a grey theme, but never override a style you picked
if [ -z "$picked" ] && [ -z "${2:-}" ] && have magick; then
  chroma="$(magick "${source_img}[0]" -resize '64x64!' -colorspace HCL -channel G -separate +channel -format '%[fx:mean]' info: 2>/dev/null)"
  awk -v c="$chroma" 'BEGIN { exit !(c != "" && c + 0 < 0.06) }' && scheme=scheme-monochrome
fi
colors="$HOME/.config/hypr/config/color.lua"
before="$(cksum "$colors" 2>/dev/null)"

if [ -n "${2:-}" ]; then
  matugen color hex "$2" -t "$scheme" -m "$mode" </dev/null 8>&-
else
  matugen image "$source_img" -t "$scheme" -m "$mode" --source-color-index 0 </dev/null 8>&- ||
    matugen image "$source_img" -t "$scheme" -m "$mode" </dev/null 8>&-
fi || { err "Matugen failed; keeping the previous theme"; exit 1; }

# GTK, Qt, KDE and recoloured icons
themectl="$qs/scripts/themectl.py"
if [ -f "$themectl" ]; then
  flags=(--force)
  [ -f "$HOME/.local/lib/gtk-live-css/libgtk-live-css.so" ] && flags+=(--no-toggle)
  python3 "$themectl" reload "${flags[@]}" 8>&- || err "theme/icon reload failed"
fi

# Lock screen, login screen and clock drawer copies
sync="$qs/scripts/wallpaper-sync.sh"
[ -f "$sync" ] && { bash "$sync" --wallpaper "$img" --skip-matugen 8>&- || echo "wallpaper-next: lock screen sync failed" >&2; }

# Running apps that don't watch their config files
pkill -USR1 -x '\.?kitty(-wrap.*)?' 2>/dev/null
pkill -USR2 -x '\.?btop(-wrap.*)?' 2>/dev/null
pkill -USR2 -x '\.?cava(-wrap.*)?' 2>/dev/null
[ -f "$HOME/.config/hypr/Scripts/restart-swayosd.sh" ] &&
  bash "$HOME/.config/hypr/Scripts/restart-swayosd.sh" 8>&-
spice="$HOME/.config/matugen/scripts/spicetify-refresh.sh"
[ -f "$spice" ] && timeout 20 bash "$spice" >/dev/null 2>&1 8>&-

# Reload Hyprland only when its colours really changed (avoids a needless hitch)
[ "$before" = "$(cksum "$colors" 2>/dev/null)" ] || hyprctl reload >/dev/null 2>&1
exit 0
