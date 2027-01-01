#!/usr/bin/env bash
# boot-sound.sh start <shell pid> | wake | splash
# Plays the chime once; calls within 15 seconds of each other count as the same event.
run="${XDG_RUNTIME_DIR:-/tmp}"
if [[ "$1" == start ]]; then
  [[ "$(cat "$run/qs-chime-pid" 2>/dev/null)" == "$2" ]] && exit 0
  echo "$2" > "$run/qs-chime-pid"
fi
exec 9>"$run/qs-chime.lock"
flock 9
now=$(date +%s); last=$(cat "$run/qs-chime-time" 2>/dev/null || echo 0)
(( now - last < 15 )) && exit 0
echo "$now" > "$run/qs-chime-time"
exec 9>&-
sleep 0.5   # give audio a moment after login or wake
pw-play --volume 0.6 "$(dirname "$0")/../tinted-splash/boot.ogg"
