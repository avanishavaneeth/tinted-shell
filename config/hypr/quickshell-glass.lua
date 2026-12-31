-- Written by Quickshell (scripts/glass-live.sh). Edits here are overwritten.
if hl.plugin and hl.plugin.hyprglass then
  local hg = hl.plugin.hyprglass
  -- Normal: flat clear pane, light frost, thin lit rim.
  local look = {
    edge_height = 0, edge_thickness_px = 14, refraction_strength = 0.45,
    chromatic_aberration = 0.15, fresnel_reflection = 0.0,
    fresnel_strength = 0.25, bevel_shadow = 0.15,
    brightness = 0.92, saturation = 1.1, vibrancy = 0.15,
  }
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
  hg.config({
    enabled = true, default_theme = 'dark', default_preset = 'qswindow',
    specular_strength = 0.0, bevel_strength = 0.01,
    windows = { live_resample_fps = 20 },
    layers = { enabled = true, preset = 'qsglass', mask_mode = 'contour', mask_threshold = 0.12,
               live_resample_fps = 20 },
  })
  for _, n in ipairs({
    'bar', 'layoutpopup', 'clipboard', 'clockdrawer', 'connection', 'desktopwidgets', 'musicwidget',
    'focushub', 'focus', 'quickmenu', 'modedial', 'kdeconnect', 'matugen', 'notification-popups',
    'notifications', 'powermenu', 'settings', 'shapedrawer', 'wallpaper', 'recorder', 'caffeine-pin',
    'holiday', 'launcher', 'caffeine',
  }) do
    hg.layer('quickshell:' .. n, { preset = 'qsglass', mask_mode = 'contour', mask_threshold = 0.12 })
  end
  -- Glass only shows through a see-through window. This multiplies with your Active / Inactive
  -- opacity (0.9 x 0.84 = about 0.76), so those sliders keep working.
  hl.window_rule({ name = 'qsglass-windows', match = { class = '.*', fullscreen = false },
                   opacity = '0.84 0.84' })
  hl.window_rule({ name = 'qsglass-solid',
                   match = { class = '^(mpv|vlc|imv|com\\.obsproject\\.Studio)$' },
                   opacity = '1.0 override 1.0 override' })
end
