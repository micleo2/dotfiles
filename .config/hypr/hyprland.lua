-- Hyprland config, split across the files required at the bottom of each
-- section. Wiki: https://wiki.hypr.land/Configuring/Start/

-------------------
---- AUTOSTART ----
-------------------

local lockscreen = require("private").load_host("lockscreen")

-- Runs once per session (not on reload).
hl.on("hyprland.start", function()
	-- hl.exec_cmd(
	-- 	"kitty +kitten panel -o clear_all_mouse_actions=no -o default_pointer_shape=arrow -o pointer_shape_when_dragging=arrow -o font_size=20 --edge=background ~/dotfiles/scripts/hypr/ttfx-background.sh"
	-- )
	-- The shell draws the wallpaper too, so nothing can show before the lock.
	if lockscreen.lock_on_start then
		hl.exec_cmd("RETRO_LOCK_ON_START=1 QT_FONT_DPI= qs -c retro")
	else
		hl.exec_cmd("QT_FONT_DPI= qs -c retro")
	end
	hl.exec_cmd("QT_FONT_DPI= qs -c gw-idle")
	hl.exec_cmd("hyprpm reload")
	hl.exec_cmd("snappy-switcher --daemon")
	hl.exec_cmd("udiskie -a -n")
	hl.exec_cmd("wl-paste --type text --watch cliphist store")
	hl.exec_cmd("wl-paste --type image --watch cliphist store")
end)

-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

-- See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Environment-variables/

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

-----------------------
---- LOOK AND FEEL ----
-----------------------

-- Refer to https://wiki.hypr.land/Configuring/Basics/Variables/
hl.config({
	general = {
		gaps_in = 0,
		gaps_out = 0,
		border_size = 1,
		col = {
			active_border = { colors = { "rgba(33ccffee)", "rgba(00ff99ee)" }, angle = 45 },
			inactive_border = "rgba(595959aa)",
		},
		resize_on_border = false, -- enable resizing windows by dragging on borders
		allow_tearing = false,
		layout = "scrolling",
	},

	decoration = {
		inactive_opacity = 0.9,
		blur = {
			enabled = true,
		},
		rounding = 0,
		shadow = {
			enabled = true,
			range = 4,
			render_power = 3,
		},
	},

	animations = {
		enabled = true,
	},
})

hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })
hl.curve("quick", { type = "bezier", points = { { 0.15, 0 }, { 0.1, 1 } } })

hl.animation({ leaf = "fade", enabled = true, speed = 4, bezier = "quick" })
hl.animation({ leaf = "windows", enabled = true, speed = 2, bezier = "easeOutQuint", style = "slide" })
hl.animation({ leaf = "workspaces", enabled = false })

-- Skip the fade-out snapshot for the QS submap overlay so it vanishes
-- instantly when the submap resets (no_anim -> no snapshot in onUnmap).
-- Lets screenshot/record captures with a short delay beat the unmap.
hl.layer_rule({
	name = "no-anim-qs-submap",
	match = { namespace = "qs-submap-overlay" },
	no_anim = true,
})
-- And for the screenshot countdown and flash: the countdown has to be gone
-- 0.1s before the capture, and the flash fades itself.
hl.layer_rule({
	name = "no-anim-qs-screenshot-timer",
	match = { namespace = "qs-screenshot-timer" },
	no_anim = true,
})
hl.layer_rule({
	name = "no-anim-qs-screenshot-flash",
	match = { namespace = "qs-screenshot-flash" },
	no_anim = true,
})
-- Same for the notification stack: an LCD module switches on, it does not
-- fade in.
hl.layer_rule({
	name = "no-anim-qs-notifications",
	match = { namespace = "qs-notifications" },
	no_anim = true,
})

hl.config({
	dwindle = {
		preserve_split = true,
	},
	master = {
		new_status = "slave",
		-- Splits (beside.lua) start out even; SUPER+I widens one side.
		mfact = 0.5,
	},
	scrolling = {
		fullscreen_on_one_column = true,
		-- New columns take the full width instead of the default half.
		column_width = 1.0,
		-- SUPER+I's colresize +conf cycles these, so it toggles half/full.
		explicit_column_widths = "0.5, 1.0",
		direction = "right",
		wrap_focus = true,
	},
})

----------------
----  MISC  ----
----------------

hl.config({
	misc = {
		force_default_wallpaper = 0, -- Set to 0 or 1 to disable the anime mascot wallpapers
		disable_hyprland_logo = true,
		disable_splash_rendering = true, -- no random quote on the background
		-- Black, like the lock screen's backdrop, so the frames between session
		-- start and the lock landing look like the lock screen still loading.
		background_color = "0x000000",
		-- Let a restarted `qs -c retro` take over a session lock left behind
		-- by a crashed one (`qs -c retro ipc call lock lock` from a TTY).
		allow_session_lock_restore = true,
		-- The lock screen blanks the displays; any input brings them back.
		key_press_enables_dpms = true,
		mouse_move_enables_dpms = true,
	},
})

hl.config({
	ecosystem = {
		no_donation_nag = true,
	},
})
-------------
-- INPUT ----
-------------

hl.config({
	input = {
		kb_layout = "us",
		kb_variant = "",
		kb_model = "",
		kb_options = "",
		kb_rules = "",

		follow_mouse = 1,

		sensitivity = 0, -- -1.0 - 1.0, 0 means no modification.

		touchpad = {
			natural_scroll = false,
		},
	},
})

-- Along the apps on the bar, which knows their order. Hyprland's own workspace
-- swipe takes named workspaces newest first, the other way round.
local function swipe_apps(step)
	return function()
		local monitor = hl.get_active_monitor()
		if monitor then
			hl.dispatch(hl.dsp.exec_cmd("qs -c retro ipc call apps-" .. monitor.name .. " " .. step))
		end
	end
end
hl.gesture({ fingers = 3, direction = "left", action = swipe_apps("next") })
hl.gesture({ fingers = 3, direction = "right", action = swipe_apps("previous") })
-- Same as SUPER + D: back to the last app.
hl.gesture({
	fingers = 3,
	direction = "down",
	action = require("beside").last_app,
})

-- Four-finger horizontal swipes cycle tabs in the focused app. Same down/up
-- split as universal-clipboard.lua so the synthetic chord can't get stuck.
local function swipe_shortcut(mods, key)
	return function()
		hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "down" }))
		hl.timer(function()
			hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "up" }))
		end, { timeout = 50, type = "oneshot" })
	end
end
hl.gesture({ fingers = 4, direction = "left", action = swipe_shortcut("CTRL", "Tab") })
hl.gesture({ fingers = 4, direction = "right", action = swipe_shortcut("CTRL + SHIFT", "Tab") })

---------------------
---- KEYBINDINGS ----
---------------------
local function M(key)
	return "SUPER + " .. key
end
local function S(key)
	return "SHIFT + " .. key
end
local function C(key)
	return "CTRL + " .. key
end

require("private").load_common("apps")
require("submap-power")
require("submap-screenshots")
require("submap-utils")
require("submap-layout")
require("submap-edit")
require("submap-topbar")
require("submap-quickchat")
require("private").load_common("ssh")
require("private").load_common("sendto")
-- SUPER + ? lists the submaps above with their activation keys; SUPER + /
-- opens a searchable index of every entry in them. Both must come after the
-- requires so every submap is registered.
require("submap-builder").generate_helper_submap()
require("submap-builder").generate_keybind_index()

-- Window binds
hl.bind(M("Q"), hl.dsp.window.close())
hl.bind(M(S("Q")), hl.dsp.window.kill())
hl.bind(M("F"), hl.dsp.window.fullscreen({ mode = "maximized" }))
hl.bind(M(S("F")), hl.dsp.window.fullscreen({ mode = "fullscreen" }))
-- Make the window believe it's fullscreen but it's not.
hl.bind(M(C("F")), hl.dsp.window.fullscreen_state({ internal = 0, client = 2 }))

-- Move/resize windows
hl.bind(M("G"), hl.dsp.window.drag(), { mouse = true })
hl.bind(M(S("G")), hl.dsp.window.resize(), { mouse = true })

-- Apps on hotkeys
hl.bind(M("Space"), hl.dsp.exec_cmd("qs -c retro ipc call launcher apps"))

-- Last window, whatever it is: tap for the previous one, hold ALT to pick.
-- SUPER+D is the same for apps.
hl.bind("ALT + Tab", hl.dsp.exec_cmd("snappy-switcher next --mod alt"), { description = "Snappy Switcher" })

-- open kitty in a directory. directory options are generated by zoxide
hl.bind(
	M("Z"),
	hl.dsp.exec_cmd(
		'bash -c \'target=$(zoxide query -l | retro-launcher -p cd); [ -n "$target" ] && kitty --directory "$target" fish\''
	)
)

-- Toggle top bar (SUPER+T is the top bar submap, see submap-topbar.lua)
hl.bind(M(S("T")), hl.dsp.exec_cmd("qs -c retro ipc call topbar toggle"))

-- Back to the last app, never to another window of this one (ALT+Tab does that)
hl.bind(M("d"), require("beside").last_app)
-- Close the split that SUPER+S made, keeping the focused window
hl.bind(M(S("S")), require("beside").close)

-- Layout-aware hjkl
local layoutAwareBinds = {
	h = {
		master = hl.dsp.focus({ direction = "left" }),
		scrolling = hl.dsp.layout("focus left"),
		monocle = hl.dsp.layout("cycleprev"),
	},
	j = { master = hl.dsp.focus({ direction = "down" }), scrolling = hl.dsp.layout("focus down") },
	k = { master = hl.dsp.focus({ direction = "up" }), scrolling = hl.dsp.layout("focus up") },
	l = {
		master = hl.dsp.focus({ direction = "right" }),
		scrolling = hl.dsp.layout("focus right"),
		monocle = hl.dsp.layout("cyclenext"),
	},
}
for key, actions in pairs(layoutAwareBinds) do
	hl.bind(M(key), function()
		local currentLayout = hl.get_active_workspace().tiled_layout
		local targetAction = actions[currentLayout]
		if targetAction then
			hl.dispatch(targetAction)
		else
			-- default fall back
			hl.dispatch(actions.master)
		end
	end)
end

-- SUPER+I: toggle the focused column between half and full width
-- (scrolling), or the master column between half and two thirds (master).
-- Hyprland can't report a workspace's mfact, so it is tracked here; a
-- workspace starts at 0.5, so the first press goes to 0.67.
local solo_border = require("solo-border")
local master_wide = {}
hl.on("workspace.created", function(workspace)
	if workspace then
		master_wide[workspace.name] = nil
	end
end)
hl.bind(M("I"), function()
	local workspace = hl.get_active_workspace()
	if not workspace then
		return
	end
	if workspace.tiled_layout == "scrolling" then
		hl.dispatch(hl.dsp.layout("colresize +conf"))
	elseif workspace.tiled_layout == "master" then
		local wide = not master_wide[workspace.name]
		master_wide[workspace.name] = wide
		hl.dispatch(hl.dsp.layout(wide and "mfact exact 0.67" or "mfact exact 0.5"))
	end
	solo_border.refresh()
end)

-- Move window with M+arrows
hl.bind(M("left"), hl.dsp.window.move({ direction = "left" }))
hl.bind(M("down"), hl.dsp.window.move({ direction = "down" }))
hl.bind(M("up"), hl.dsp.window.move({ direction = "up" }))
hl.bind(M("right"), hl.dsp.window.move({ direction = "right" }))

hl.bind(M(S("left")), hl.dsp.layout("swapcol l"))
hl.bind(M(S("right")), hl.dsp.layout("swapcol r"))

-- clipboard
require("universal-clipboard")
hl.bind(M(S("V")), hl.dsp.exec_cmd("cliphist list | retro-launcher -p clip | cliphist decode | wl-copy && wl-paste"))

-- dictation. Hold is typed on release: the --model override (Parakeet's
-- non-streaming model) makes that one recording non-streaming, because
-- streaming would type while SUPER is still held. Toggle uses the default
-- engine (Parakeet streaming).
hl.bind(M("R"), hl.dsp.exec_cmd("voxtype record start --model parakeet-ultra-Q8_0.gguf"))
hl.bind(M("R"), hl.dsp.exec_cmd("voxtype record stop"), { release = true })
hl.bind(M(S("R")), hl.dsp.exec_cmd("voxtype record toggle"))

-- Laptop multimedia keys for volume and LCD brightness.
-- Volume goes through the shell (taskbar/VolumeWidget.qml) rather than
-- straight to wpctl so the OSD flashes and the step matches the chip.
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("qs -c retro ipc call volume up"), { locked = true, repeating = true })
hl.bind(
	"XF86AudioLowerVolume",
	hl.dsp.exec_cmd("qs -c retro ipc call volume down"),
	{ locked = true, repeating = true }
)
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("qs -c retro ipc call volume mute"), { locked = true })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })

-- Requires playerctl
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })

-- Brightness
hl.bind(
	"XF86MonBrightnessUp",
	hl.dsp.exec_cmd("qs -c retro ipc call brightness up"),
	{ locked = true, repeating = true }
)
hl.bind(
	"XF86MonBrightnessDown",
	hl.dsp.exec_cmd("qs -c retro ipc call brightness down"),
	{ locked = true, repeating = true }
)

require("private").load_common("window-workspace-rules")

-------------------
----- DISPLAY -----
-------------------
-- Per-machine displays, read from dotfiles-private.
require("private").load_host("monitors")
hl.env("QT_FONT_DPI", "192")
-- Unscale XWayland to fix blurry applications
hl.config({
	xwayland = {
		force_zero_scaling = true,
	},
})
