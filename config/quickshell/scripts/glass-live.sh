#!/usr/bin/env bash
# Live glass for the shell and, optionally, app windows (HyprGlass plugin).
#
# HyprGlass applies hg.layer() and hg.preset() only when Hyprland reloads its config, so
# `hyprctl eval` cannot set them up. This writes a small Lua file, loads it from
# hyprland.lua (added once, with a backup) and reloads only when something changed.
#
# Usage: glass-live.sh SHELL(on|off) WINDOWS(on|off) [liquid|normal|water]
# Exit: 0 ok   3 plugin not loaded   4 could not set up hyprland.lua   5 Hyprland rejected it
set -u
usage() { echo "Usage: $0 on|off [on|off] [liquid|normal|water]" >&2; exit 2; }
case "${1:-}" in on) shell=true ;; off) shell=false ;; *) usage ;; esac
case "${2:-off}" in on) windows=true ;; off) windows=false ;; *) usage ;; esac
style="${3:-liquid}"; [[ "$style" =~ ^(liquid|normal|water)$ ]] || usage
on=false; { $shell || $windows; } && on=true


if $on; then hyprctl hyprglass status 2>/dev/null | grep -q '^hyprglass ' || exit 3; fi

dir="${XDG_CONFIG_HOME:-$HOME/.config}/hypr"
main="$dir/hyprland.lua"
file="$dir/quickshell-glass.lua"
sunfile="$dir/quickshell-glass-sun.lua"

[[ -f "$main" ]] || exit 4

generate() {
  echo '-- Written by Quickshell (scripts/glass-live.sh). Edits here are overwritten.'
  echo 'if hl.plugin and hl.plugin.hyprglass then'
  echo '  local hg = hl.plugin.hyprglass'
  if ! $on; then
    echo '  hg.config({ enabled = false, layers = { enabled = false } })'
    echo 'end'
    return
  fi
  cat <<'LUA'
LUA
  if [[ "$style" == liquid ]]; then
    cat <<'LUA'
  -- Liquid: a real lens at the edge. Shell and windows bend light the same way.
  local look = {
    edge_height = 24, edge_thickness_px = 18, refraction_strength = 0.6,
    chromatic_aberration = 0.12, fresnel_reflection = 0.22,
    fresnel_strength = 0.2, bevel_shadow = 0.12,
    brightness = 0.94, saturation = 1.15, vibrancy = 0.18,
  }
LUA
  elif [[ "$style" == water ]]; then
    cat <<'LUA'
  -- Water: clearest, with a deep rounded edge that bends and reflects strongly.
  local look = {
    edge_height = 52, edge_thickness_px = 34, refraction_strength = 0.95,
    chromatic_aberration = 0.1, fresnel_reflection = 0.18,
    fresnel_strength = 0.16, bevel_shadow = 0.04,
    brightness = 0.96, saturation = 1.2, vibrancy = 0.2,
  }
LUA
  else
    cat <<'LUA'
  -- Normal: flat clear pane, light frost, thin lit rim.
  local look = {
    edge_height = 0, edge_thickness_px = 14, refraction_strength = 0.45,
    chromatic_aberration = 0.15, fresnel_reflection = 0.0,
    fresnel_strength = 0.25, bevel_shadow = 0.15,
    brightness = 0.92, saturation = 1.1, vibrancy = 0.15,
  }
LUA
  fi
  cat <<'LUA'
  local function glass(name, blur)
    local p = {
      blur_strength = blur, blur_iterations = 2, noise_strength = 0.0, lens_distortion = look.edge_height > 30 and 0.12 or 0.0,
      bevel_size = 1.5, tint_color = 0x00000000, contrast = 1.0,
      adaptive_dim = 0.25, adaptive_boost = 0.0,
    }
    for k, v in pairs(look) do p[k] = v end
    hg.preset(name, p)
  end
  local shell_blur = look.edge_height > 30 and 0.25 or look.edge_height > 0 and 0.5 or 0.6
  local window_blur = shell_blur + 0.2   -- nearly the shell's glass, a touch more for text
  glass('qsglass', shell_blur)   -- shell: clear
  glass('qswindow', window_blur)    -- app windows
LUA
  printf '  hg.config({\n    enabled = %s, default_theme = %s, default_preset = %s,\n' "$windows" "'dark'" "'qswindow'"
  printf '    specular_strength = 0.0, bevel_strength = 0.01,\n'
  printf '    windows = { live_resample_fps = 20 },\n'
  # mask_threshold 0.12 sits between the dim behind menus (0.06) and the panel fill (0.18+)
  printf "    layers = { enabled = %s, preset = 'qsglass', mask_mode = 'contour', mask_threshold = 0.12,\n" "$shell"
  printf '               live_resample_fps = 20 },\n  })\n'
  if $shell; then
    cat <<'LUA'
  for _, n in ipairs({
    'bar', 'layoutpopup', 'clipboard', 'clockdrawer', 'connection', 'desktopwidgets', 'musicwidget',
    'focushub', 'focus', 'quickmenu', 'modedial', 'kdeconnect', 'matugen', 'notification-popups',
    'notifications', 'powermenu', 'settings', 'shapedrawer', 'wallpaper', 'recorder', 'caffeine-pin',
    'holiday', 'launcher', 'caffeine',
  }) do
    hg.layer('quickshell:' .. n, { preset = 'qsglass', mask_mode = 'contour', mask_threshold = 0.12 })
  end
LUA
    if [[ "$style" != normal ]]; then
      cat <<'LUA'
  -- These menus slide and fade by themselves; a compositor pop-in on top would fight that.
  hl.layer_rule({ name = 'qsglass-menus', no_anim = true, match = { namespace =
    '^quickshell:(quickmenu|settings|powermenu|shapedrawer|clipboard|clockdrawer|connection|kdeconnect|matugen|notifications|recorder|holiday|launcher|caffeine)$' } })
LUA
    fi
  fi
  if $windows; then
    cat <<'LUA'
  -- Glass only shows through a see-through window. This multiplies with your Active / Inactive
  -- opacity (0.9 x 0.84 = about 0.76), so those sliders keep working.
  hl.window_rule({ name = 'qsglass-windows', match = { class = '.*', fullscreen = false },
                   opacity = '0.84 0.84' })
  hl.window_rule({ name = 'qsglass-solid',
                   match = { class = '^(mpv|vlc|imv|com\\.obsproject\\.Studio)$' },
                   opacity = '1.0 override 1.0 override' })
LUA
  fi
  echo 'end'
}

changed=false
rm -f "$sunfile"   # the old time-of-day light
tmp=$(mktemp) || exit 4
generate > "$tmp"
if ! cmp -s "$tmp" "$file"; then
  # nothing to switch off if glass was never set up
  if $on || [[ -f "$file" ]]; then cp "$tmp" "$file" || { rm -f "$tmp"; exit 4; }; changed=true; fi
fi
rm -f "$tmp"

if $on && ! grep -q 'quickshell-glass\.lua' "$main"; then
  # a top level `return` would make an appended line a syntax error
  grep -q '^return\b' "$main" && exit 4
  [[ -f "$main.before-glass" ]] || cp "$main" "$main.before-glass" || exit 4
  printf '\n-- Quickshell glass\npcall(dofile, "%s")\n' "$file" >> "$main" || exit 4
  changed=true
fi

if $changed; then
  hyprctl reload >/dev/null 2>&1 || exit 5
  [[ "$(hyprctl configerrors 2>/dev/null)" == *hyprglass* ]] && exit 5
fi
exit 0
