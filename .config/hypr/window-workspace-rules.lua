-----------------------
---- WINDOWS RULES ----
-----------------------

hl.window_rule({
	name = "suppress-maximize-events",
	match = { class = ".*" },
	suppress_event = "maximize",
})

hl.window_rule({
	-- Fix some dragging issues with XWayland
	name = "fix-xwayland-drags",
	match = {
		class = "^$",
		title = "^$",
		xwayland = true,
		float = true,
		fullscreen = false,
		pin = false,
	},
	no_focus = true,
})

-- Apps get their workspaces from the app table (dotfiles-private
-- common/hypr/apps.lua) through beside.lua's `place`.

-- games
hl.window_rule({
	-- Only the real game window; dialogs float and stay readable
	match = {
		class = "steam_app_(.*)",
		float = false,
	},
	fullscreen = true,
})
hl.window_rule({
	match = {
		class = "^(factorio)$",
	},
	fullscreen = true,
})
hl.window_rule({
	match = {
		class = "^(com.moonlight_stream.Moonlight)$",
	},
	fullscreen = true,
})

-- Floating kitty windows: anything launched through submap-builder's
-- kitty_float, or any kitty started with this title prefix.
hl.window_rule({
	name = "kitty-float",
	match = { title = "^kitty-float: .*" },
	float = true,
	center = true,
	size = "1200 680",
})

-- Hyprland-run windowrule
hl.window_rule({
	name = "move-hyprland-run",
	match = { class = "hyprland-run" },
	move = "20 monitor_h-120",
	float = true,
})
