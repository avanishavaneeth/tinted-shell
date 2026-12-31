-- █▀▀▀▓ ▀▀▀▀▀ ▀▀▀▀▀▀ █▀  ▓ ▀▀▀▀▀ ▀▀▀▀▄
-- ██  ▒ ██▀▀▀   ██   ██  ▒ ██▀▀▀ ██  ▒
-- ▓█  ░ ▓█  ▓   ▓█   ▓█▄▄░ ▓█  ▓ ▓█▄▄▀
-- ▒█▄▄░ ▒█  ▒   ▒█   ▒█  ░ ▒█  ▒ ▒█  ▒
-- ░█  █ ░█  ░   ░█   ░█  █ ░█  ░ ░█  ░
-- ██  █ ██▄▄█   ██   ██  █ ██▄▄█ ██  █
-- ▀▀  ▀ ▀▀▀▀▀   ▀▀   ▀▀  ▀ ▀▀▀▀▀ ▀▀  ▀

require("config.color")
require("config.monitors")
require("config.autostart")
require("config.environment")
require("config.misc")
require("config.input")
require("config.workspaces")
require("config.keybindings")
require("config.look")
-- User overrides written by Settings (ricectl.py). look.lua holds the defaults;
-- this must load after it so the overrides win.
require("config.settings")

-- gtk-live-css: open GTK apps re-apply ~/.config/gtk-{3,4}.0/gtk.css as soon
-- as it changes. See https://github.com/benredrew/gtk-live-css.
-- Only when installed, and appended: NixOS already uses this variable for dconf/gvfs.
local live = os.getenv("HOME") .. "/.local/lib/gtk-live-css"
if os.execute('test -d "' .. live .. '"') then
	local old = os.getenv("GIO_EXTRA_MODULES")
	if not (old and old:find(live, 1, true)) then
		hl.env("GIO_EXTRA_MODULES", old and (old .. ":" .. live) or live)
	end
end
if hl.plugin.hyprglass then
	hl.plugin.hyprglass.config({ enabled = false })
end
hl.on("hyprland.start", function()
	hl.exec_cmd("hyprpm reload -n")
end)

-- Quickshell glass
pcall(dofile, "/home/mello/.config/hypr/quickshell-glass.lua")
