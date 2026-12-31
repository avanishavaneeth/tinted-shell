#!/usr/bin/env bash
# Persist a picker selection and hand it to the existing wallpaper transition.
# This does not implement or alter transitions; it only keeps the selected path
# consistent for the picker, Matugen panel and lock-screen wallpaper cache.
set -euo pipefail

WALL="${1:-}"
if [[ -z "$WALL" || ! -f "$WALL" ]]; then
  printf 'wallpaper-picker-apply: wallpaper file not found: %s\n' "$WALL" >&2
  exit 2
fi
shift

NEXT_SCRIPT="${WALLPAPER_NEXT_SCRIPT:-$HOME/.config/hypr/Scripts/wallpaper-next.sh}"
if [[ ! -f "$NEXT_SCRIPT" ]]; then
  printf 'wallpaper-picker-apply: transition script not found: %s\n' "$NEXT_SCRIPT" >&2
  exit 127
fi

STATE_DIR="$HOME/.local/state/hypr-wallpaper"
CACHE_DIR="$HOME/.cache/wallpaper"
PENDING="$STATE_DIR/picker-pending"
LAST_APPLIED="$STATE_DIR/picker-last"
mkdir -p "$STATE_DIR" "$CACHE_DIR"

# A plain fade, unless a transition type was explicitly chosen (Settings or AWWW_TRANSITION).
if [[ -z "${AWWW_TRANSITION:-}" ]] && ! grep -Eq '"type"[[:space:]]*:[[:space:]]*"(none|simple|fade|left|right|top|bottom|wipe|wave|grow|center|any|outer|random)"' "$STATE_DIR/transition.json" 2>/dev/null; then
  export AWWW_TRANSITION=fade
fi

write_atomic() {
  local destination="$1" value="$2" temporary
  temporary="$(mktemp "${destination}.XXXXXX")"
  if ! printf '%s\n' "$value" > "$temporary"; then
    rm -f "$temporary"
    return 1
  fi
  mv -f "$temporary" "$destination"
}

# Publish the request separately so the picker can restore it even if opened
# during a transition. Do not overwrite current yet: the transition engine may
# need the previous path to calculate its normal animation.
write_atomic "$PENDING" "$WALL"
cleanup_pending() { rm -f "$PENDING"; }
trap cleanup_pending EXIT

# Let the existing transition script see the previous wallpaper state while
# it computes/runs its transition. Only publish the committed current path after
# a successful return, so this wrapper cannot alter the effect.
set +e
bash "$NEXT_SCRIPT" "$WALL" "$@"
status=$?
set -e

if [[ $status -eq 0 ]]; then
  # Reassert the exact original source. The transition/sync script may already
  # have written it; doing so here also covers installations where it does not.
  write_atomic "$LAST_APPLIED" "$WALL"
  write_atomic "$STATE_DIR/current" "$WALL"
  write_atomic "$CACHE_DIR/path" "$WALL"
fi
exit "$status"
