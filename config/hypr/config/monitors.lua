------------------
---- MONITORS ----
------------------

-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
-- Any screen, laptop or desktop: its preferred resolution, placed automatically.
-- For a fixed setup, add a rule with the name shown by `hyprctl monitors`.
hl.monitor({
	output = "",
	mode = "preferred",
	position = "auto",
	scale = 1,
})
