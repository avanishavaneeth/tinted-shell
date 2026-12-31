#!/usr/bin/env bash
# launcher.sh <mode>
#   drun   — app launcher (Super+Space)
#   run    — run shell command (Super+Shift+Space)
#   search — search online via your rofi web-search mode (Super+Alt+Space)
set -euo pipefail

mode="${1:-drun}"

have() { command -v "$1" >/dev/null 2>&1; }

ROFI_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/rofi"
WEB_SEARCH_SCRIPT="$ROFI_DIR/web-search"
WEB_SEARCH_THEME="$ROFI_DIR/web-search.rasi"

search_online() {
  if ! have rofi; then
    notify-send "Launcher" "Install rofi" 2>/dev/null || true
    exit 1
  fi

  if [[ -f "$WEB_SEARCH_SCRIPT" ]]; then
    chmod +x "$WEB_SEARCH_SCRIPT" 2>/dev/null || true
    args=( -show web-search -modi "web-search:$WEB_SEARCH_SCRIPT" )
    [[ -f "$WEB_SEARCH_THEME" ]] && args+=( -theme "$WEB_SEARCH_THEME" )
    exec rofi "${args[@]}"
  fi

  fallback_args=( -dmenu -p '󰍉 ' )
  [[ -f "$WEB_SEARCH_THEME" ]] && fallback_args+=( -theme "$WEB_SEARCH_THEME" )
  query="$(rofi "${fallback_args[@]}" 2>/dev/null || true)"
  [[ -n "${query:-}" ]] || exit 0
  encoded="$(python3 -c 'import sys,urllib.parse; print(urllib.parse.quote(sys.argv[1]))' "$query")"
  url="https://duckduckgo.com/?q=${encoded}&t=ffab&ia=web"
  xdg-open "$url" >/dev/null 2>&1 &
  exit 0
}

# Quickshell Launcher in Focus mode, or always if picked in Settings. Otherwise Rofi.
if have qs && [[ "$(qs ipc call launcher focusMode 2>/dev/null || true)" == "true" ]]; then
  case "$mode" in
    search) exec qs ipc call launcher web ;;
    run)    exec qs ipc call launcher run ;;
    *)      exec qs ipc call launcher toggle ;;
  esac
fi

case "$mode" in
  search) search_online ;;
  run)
    if have rofi; then exec rofi -show run
    elif have fuzzel; then exec fuzzel --dmenu --prompt 'run: ' | sh
    elif have wofi; then exec wofi --show run
    fi
    ;;
  drun|*)
    if have rofi; then exec rofi -show drun
    elif have fuzzel; then exec fuzzel
    elif have wofi; then exec wofi --show drun
    fi
    ;;
esac

notify-send "Launcher" "Install rofi (or fuzzel/wofi)" 2>/dev/null || true
exit 1
