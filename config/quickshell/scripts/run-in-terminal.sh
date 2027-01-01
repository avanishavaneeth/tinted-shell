#!/usr/bin/env bash
# Runs a command in a terminal and keeps it open so the result can be read.
#   run-in-terminal.sh install <package>   |   run-in-terminal.sh run <command line>
case "$1" in
  install) script='sudo dnf install -- "$1"' ;;
  run)     script='eval "$1"' ;;
  *)       exit 2 ;;
esac
script="$script; echo; read -rp 'Press Enter to close'"
for t in "${TERMINAL:-}" kitty foot alacritty ghostty; do
  [[ -n "$t" ]] && command -v "$t" >/dev/null || continue
  case "$(basename "$t")" in
    kitty|foot) exec "$t" bash -c "$script" _ "$2" ;;
    *)          exec "$t" -e bash -c "$script" _ "$2" ;;
  esac
done
notify-send "Launcher" "No terminal found. Set \$TERMINAL."
