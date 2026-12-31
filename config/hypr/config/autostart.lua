-------------------
---- AUTOSTART ----
-------------------
local path = 'export PATH="$HOME/.local/bin:$PATH"; '
local function run(cmd)
	hl.exec_cmd(path .. cmd)
end

-- Use the patched Quickshell binary that successfully initialized Qt WebEngine.
-- This keeps both the splash screen and the main shell on the same executable.
local qs = '"$HOME/.local/bin/qs"'

hl.on("hyprland.start", function()
	run(qs .. " -p ~/.config/quickshell/tinted-splash/shell.qml")
	run("command -v sddm-wall-watch >/dev/null && exec sddm-wall-watch")
	-- Starts awww-daemon and brings back the last wallpaper (image or video)
	run("bash ~/.config/hypr/Scripts/wallpaper-next.sh --restore")
	run("bash ~/.config/hypr/Scripts/restart-swayosd.sh")
	run("hyprsunset")
	run("systemctl --user start hyprpolkitagent")
	run("systemctl --user is-active -q hypridle || pgrep -f '(^|/)hypridle( |$)' >/dev/null || exec hypridle")
	run("hyprpm reload -n")
	run(qs .. " -c ~/.config/quickshell")
end)
