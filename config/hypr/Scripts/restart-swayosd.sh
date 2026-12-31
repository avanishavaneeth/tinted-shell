#!/usr/bin/env bash
# Restart SwayOSD and explicitly load the Matugen-generated stylesheet.
set -euo pipefail

server="$(command -v swayosd-server || true)"
if [[ -z "$server" ]]; then
  echo "restart-swayosd: swayosd-server is not installed; skipping" >&2
  exit 0
fi

config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
style="$config_home/swayosd/style.css"
style_args=()
if [[ -s "$style" ]]; then
  style_args=(--style "$style")
else
  echo "restart-swayosd: generated style.css is missing; starting with the packaged default" >&2
fi

# Stop the old process and wait briefly for it to release its Wayland resources.
pkill -x '\.?swayosd-server' >/dev/null 2>&1 || true
for _ in {1..30}; do
  if ! pgrep -x '\.?swayosd-server' >/dev/null 2>&1; then
    break
  fi
  sleep 0.05
done

# Detach it from the short-lived Hyprland/Quickshell command process.
if command -v setsid >/dev/null 2>&1; then
  setsid -f "$server" "${style_args[@]}" </dev/null >/dev/null 2>&1
else
  nohup "$server" "${style_args[@]}" </dev/null >/dev/null 2>&1 &
fi

# Verify that the replacement server actually came up.
for _ in {1..40}; do
  if pgrep -x '\.?swayosd-server' >/dev/null 2>&1; then
    exit 0
  fi
  sleep 0.05
done

echo "restart-swayosd: server did not start; check swayosd-server manually" >&2
exit 1
