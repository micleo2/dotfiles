-- A window that fills its monitor on its own has nothing to be told apart
-- from, so it loses its border: the only window of a workspace, any window
-- under monocle, a full-width column under scrolling, a maximised window.
--
-- Filling is read off the window's size rather than worked out per layout,
-- so whatever makes a window that large counts. A float on the workspace
-- keeps the borders, since then two windows show at once.
--
-- Hyprland has no event for a window changing size, so the binds that
-- resize or retile call refresh() themselves.

local M = {}

-- A bordered window is inset by its border on every side.
local BORDER = 1

local function xy(v)
	return v.x or v[1], v.y or v[2]
end

-- The size a tiled window has to reach to fill its monitor, bar and all.
local function work_area(monitor)
	local w, h = monitor.size.width, monitor.size.height
	if monitor.transform % 2 == 1 then
		w, h = h, w
	end
	local r = monitor.reserved
	return w / monitor.scale - r.left - r.right, h / monitor.scale - r.top - r.bottom
end

local function shown(w)
	return w.mapped and not w.hidden and w.workspace ~= nil and w.monitor ~= nil
end

-- Whether each window has its border off, by address. Unknown after a
-- reload, when the windows still carry what the last run set on them.
local borderless = {}

local function apply()
	local windows = {}
	local floats = {}
	for _, w in ipairs(hl.get_windows()) do
		if shown(w) then
			table.insert(windows, w)
			if w.floating then
				floats[w.workspace.name] = true
			end
		end
	end

	local seen = {}
	for _, w in ipairs(windows) do
		local solo = false
		if not w.floating and not floats[w.workspace.name] then
			local width, height = xy(w.size)
			local area_width, area_height = work_area(w.monitor)
			solo = width + 2 * BORDER >= area_width and height + 2 * BORDER >= area_height
		end
		seen[w.address] = solo
		if borderless[w.address] ~= solo then
			hl.dispatch(hl.dsp.window.set_prop({
				window = w,
				prop = "border_size",
				value = solo and 0 or "unset",
			}))
		end
	end
	borderless = seen
end

-- Hyprland is mid-change while an event or a bind runs, so the work waits
-- a tick.
local scheduled = false
function M.refresh()
	if scheduled then
		return
	end
	scheduled = true
	hl.timer(function()
		scheduled = false
		apply()
	end, { timeout = 1, type = "oneshot" })
end

for _, event in ipairs({
	"window.open",
	"window.close",
	"window.destroy",
	"window.active",
	"window.fullscreen",
	"window.move_to_workspace",
	"window.update_state",
	"workspace.active",
	"workspace.move_to_monitor",
	"monitor.layout_changed",
	"layer.opened",
	"layer.closed",
}) do
	hl.on(event, M.refresh)
end

M.refresh()

return M
