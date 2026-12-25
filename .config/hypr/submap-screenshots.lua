-- Screenshot/record map: tap SUPER+PRINT to enter a submap for capturing screenshots and recordings.
local submap_builder = require("submap-builder")

local submap_options_per_key = {
	o = { label = "ocr region", exec_cmd = "~/dotfiles/scripts/ocr-region-select.sh" },
	p = { label = "hyprpicker", exec_cmd = "hyprpicker -a" },
	-- The 0.1s delay gives the submap time to reset and the (no_anim)
	-- overlay time to unmap before the capture starts, so the overlay
	-- never ends up in screenshots/recordings.
	i = { label = "instant-replay", exec_cmd = "sleep 0.1 && gsr-ui-cli replay-save" },
	r = { label = "toggle-recording", exec_cmd = "sleep 0.1 && gsr-ui-cli toggle-record" },
	["SHIFT+R"] = { label = "toggle-recording-region", exec_cmd = "sleep 0.1 && gsr-ui-cli toggle-record-region" },
	s = { label = "screenshot", exec_cmd = "sleep 0.1 && gsr-ui-cli take-screenshot" },
	["SHIFT+S"] = { label = "screenshot-region", exec_cmd = "sleep 0.1 && gsr-ui-cli take-screenshot-region" },
	-- Timed: the shell counts down three seconds (osd/Screenshot.qml), then
	-- runs screenshot.sh. For a menu or hover state that a held key would
	-- close. The region is drawn first, then the countdown starts; pressing
	-- the key again while it counts cancels.
	t = { label = "screenshot-timer", exec_cmd = "qs -c retro ipc call screenshot timer screen" },
	["SHIFT+T"] = {
		label = "screenshot-region-timer",
		exec_cmd = "sleep 0.1 && qs -c retro ipc call screenshot timer region",
	},
	w = { label = "screenshot-window", exec_cmd = "sleep 0.1 && ~/dotfiles/scripts/screenshot.sh window" },
	-- CTRL variants: clipboard only, nothing saved to disk. gsr-ui has no
	-- per-call switch for that, so these go through grim instead.
	["CTRL+S"] = {
		label = "screenshot-clipboard",
		exec_cmd = "sleep 0.1 && ~/dotfiles/scripts/screenshot.sh screen --clipboard-only",
	},
	["CTRL+SHIFT+S"] = {
		label = "screenshot-region-clipboard",
		exec_cmd = "sleep 0.1 && ~/dotfiles/scripts/screenshot.sh region --clipboard-only",
	},
	["CTRL+W"] = {
		label = "screenshot-window-clipboard",
		exec_cmd = "sleep 0.1 && ~/dotfiles/scripts/screenshot.sh window --clipboard-only",
	},
}

submap_builder.define_submap("screenshots", "SUPER+PRINT", submap_options_per_key)
