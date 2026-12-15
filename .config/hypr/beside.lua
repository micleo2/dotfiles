-- Going to windows and putting them side by side, by app.
--
-- A target is an app: how its windows are recognised and how to start one.
--   name       label, also the window list's header
--   class      window class, whole, any case
--   prefix     start of the window class (web apps)
--   title      text found in the window title
--   not_title  Lua patterns; a window whose title matches one is not this app
--   launch     command that opens a window
--   multi      launching again opens another window
--   home       workspace a new window opens on
-- With no class, prefix or title the app is started every time.
--
-- A split is two tiled windows alone on a workspace named split-<n>. Each
-- carries a home-<workspace> tag, where it goes when the split ends; the tags
-- live in Hyprland, so splits outlast a config reload. Whatever leaves one
-- window in a split, or a third, is put right by `tidy`.
local M = {}

local SPLIT = "split-"
local MAX_SPLITS = 9
-- How long a started app has to show its window and still land beside.
local LAUNCH_SECONDS = 30

for i = 1, MAX_SPLITS do
	hl.workspace_rule({ workspace = "name:" .. SPLIT .. i, layout = "master" })
end

-- Addresses, so a closed window is just one that is no longer found.
local last_partner = {}
-- {anchor, target, expires}: the launch that should land beside.
local pending
-- {verb, anchor, windows}: what the open window list shows.
local choices

---------------
---- STATE ----
---------------

local function find(address)
	return address and hl.get_window("address:" .. address)
end

local function same(a, b)
	return a ~= nil and b ~= nil and a.address == b.address
end

local function in_split(w)
	return w.workspace ~= nil and w.workspace.name:find("^" .. SPLIT:gsub("%-", "%%-") .. "%d+$") ~= nil
end

-- Tiled windows matching `keep`, last focused first.
local function windows(keep)
	local found = {}
	for _, w in ipairs(hl.get_windows()) do
		if w.mapped and not w.floating and w.workspace and not w.workspace.special and (not keep or keep(w)) then
			table.insert(found, w)
		end
	end
	table.sort(found, function(a, b)
		return a.focus_history_id < b.focus_history_id
	end)
	return found
end

-- A tag set at runtime may be listed with a trailing "*".
local function home_tag(w)
	local tags = type(w.tags) == "table" and w.tags or { w.tags }
	for _, tag in ipairs(tags) do
		local home = tostring(tag):match("^home%-(.-)%*?$")
		if home then
			return home
		end
	end
end

-- The other half. A window that only opened in the split has no tag yet.
local function partner(w)
	if not in_split(w) then
		return nil
	end
	return windows(function(o)
		return o.workspace.name == w.workspace.name and home_tag(o) ~= nil and not same(o, w)
	end)[1]
end

local function belongs(target, w)
	local class, title = (w.class or ""):lower(), w.title or ""
	for _, pattern in ipairs(target.not_title or {}) do
		if title:find(pattern) then
			return false
		end
	end
	if target.class then
		return class == target.class:lower()
	elseif target.prefix then
		return class:sub(1, #target.prefix) == target.prefix:lower()
	elseif target.title then
		return title:find(target.title, 1, true) ~= nil
	end
	return false
end

local function has_matcher(target)
	return (target.class or target.prefix or target.title) ~= nil
end

local function windows_of(target)
	return windows(function(w)
		return belongs(target, w)
	end)
end

local function selector(workspace_name)
	return workspace_name:find("^%d+$") and workspace_name or ("name:" .. workspace_name)
end

-----------------
---- ACTIONS ----
-----------------

local function focus(w)
	hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
end

-- `follow` takes focus and the screen along.
local function move(w, workspace_name, follow)
	hl.dispatch(hl.dsp.window.move({
		window = "address:" .. w.address,
		workspace = selector(workspace_name),
		follow = follow or false,
	}))
end

local function tag(w, change)
	hl.dispatch(hl.dsp.window.tag({ window = "address:" .. w.address, tag = change }))
end

local function send_home(w)
	local home = home_tag(w)
	if home then
		tag(w, "-home-" .. home)
	end
	move(w, home or "1")
end

local function free_split()
	for i = 1, MAX_SPLITS do
		local name = SPLIT .. i
		if #windows(function(w)
			return w.workspace.name == name
		end) == 0 then
			return name
		end
	end
end

-- Move `w` into split `name`, to go to workspace `home` afterwards.
local function join(w, name, home, follow)
	if not home_tag(w) then
		tag(w, "+home-" .. home)
	end
	if (w.fullscreen or 0) ~= 0 then
		hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = "address:" .. w.address }))
	end
	if w.workspace.name ~= name then
		move(w, name, follow)
	end
end

-- Put `guest` beside `anchor`, replacing what was there. The anchor keeps
-- its side; the guest gets focus.
local function pair(anchor, guest, guest_home)
	local old = partner(anchor)
	if same(old, guest) then
		return focus(guest)
	end
	local name = in_split(anchor) and anchor.workspace.name or free_split()
	if not name then
		return
	end
	local on_right = old ~= nil and (anchor.at.x or anchor.at[1]) > (old.at.x or old.at[1])

	-- The anchor is made active and then followed into the split, so that some
	-- window is active throughout: once none is, Hyprland can settle on that
	-- even after a later focus. A guest that has just opened is active.
	if not same(hl.get_active_window(), anchor) then
		focus(anchor)
	end

	-- Home tags first: a window that opened in this split is not its member.
	local left_behind = not same(anchor, partner(guest)) and partner(guest) or nil
	-- A window that opened inside the split goes where its anchor goes.
	local anchor_home = home_tag(anchor) or anchor.workspace.name
	local home = guest_home or (in_split(guest) and anchor_home or guest.workspace.name)
	if old and home_tag(old) then
		send_home(old)
	end
	if left_behind and left_behind.workspace.name ~= name and home_tag(left_behind) then
		send_home(left_behind)
	end
	join(anchor, name, anchor_home, true)
	join(guest, name, home)
	if on_right then
		-- Acts on the focused window.
		focus(anchor)
		hl.dispatch(hl.dsp.layout("swapwithmaster"))
	end
	focus(guest)

	last_partner[anchor.address] = guest.address
	last_partner[guest.address] = anchor.address
end

-- Both windows go home; `w` stays on screen.
local function unpair(w)
	local other = partner(w)
	if other then
		send_home(other)
	end
	send_home(w)
	focus(w)
end

local function launch(target)
	hl.dispatch(hl.dsp.exec_cmd(target.launch))
end

local function launch_alone(target)
	if target.home then
		hl.dispatch(hl.dsp.focus({ workspace = selector(target.home) }))
	end
	launch(target)
end

local function launch_beside(target, anchor)
	pending = { anchor = anchor.address, target = target, expires = os.time() + LAUNCH_SECONDS }
	launch(target)
end

-- The window to put things beside: not a float, which has no half to give.
local function anchor_window()
	local w = hl.get_active_window()
	if w and w.mapped and not w.floating and w.workspace and not w.workspace.special then
		return w
	end
end

---------------------
---- WINDOW LIST ----
---------------------

local function sh_quote(s)
	return "'" .. s:gsub("'", "'\\''") .. "'"
end

-- Show `list` in the shell's launcher; the choice comes back to M.choose as
-- an index, so a window title never reaches a command unquoted.
local function choose_from(list, lines, verb, prompt, options)
	choices = { verb = verb, anchor = (anchor_window() or {}).address, windows = {} }
	local quoted = {}
	for i, w in ipairs(list) do
		choices.windows[i] = w.address
		quoted[i] = sh_quote((lines[i]:gsub("%c", " ")))
	end
	hl.dispatch(
		hl.dsp.exec_cmd(
			"n=$(printf '%s\\n' "
				.. table.concat(quoted, " ")
				.. " | retro-launcher --index "
				.. options
				.. " -p "
				.. sh_quote(prompt)
				.. ") && hyprctl eval \"require('beside').choose($n)\""
		)
	)
end

function M.choose(index)
	local picked = choices
	choices = nil
	local w = picked and find(picked.windows[index])
	if not w then
		return
	end
	local anchor = find(picked.anchor)
	if picked.verb == "beside" and anchor then
		if not same(w, anchor) then
			pair(anchor, w)
		end
	else
		focus(w)
	end
end

-- Every window of `target`, numbered in the order they opened so a number
-- keeps its window. `wanted` is the last used one not already on screen.
local function list_app(target, verb, wanted, here, other)
	local list = windows_of(target)
	table.sort(list, function(a, b)
		return tonumber(a.stable_id, 16) < tonumber(b.stable_id, 16)
	end)
	local lines, selected = {}, 1
	for i, w in ipairs(list) do
		local mark = same(w, here) and "(here) " or same(w, other) and "(beside) " or ""
		lines[i] = i .. "  " .. mark .. w.title
		if same(w, wanted) then
			selected = i
		end
	end
	choose_from(list, lines, verb, target.name .. (verb == "beside" and " beside" or ""), "--number --select " .. selected)
end

-- Every window but this one, last used first.
function M.search(verb)
	return function()
		local here = hl.get_active_window()
		local list = windows(function(w)
			return not same(w, here)
		end)
		local lines = {}
		for i, w in ipairs(list) do
			lines[i] = w.title .. "  " .. w.class
		end
		if #list > 0 then
			choose_from(list, lines, verb, verb == "beside" and "beside" or "go to", "")
		end
	end
end

---------------
---- VERBS ----
---------------

local function without(list, a, b)
	local rest = {}
	for _, w in ipairs(list) do
		if not same(w, a) and not same(w, b) then
			table.insert(rest, w)
		end
	end
	return rest
end

local function contains(list, w)
	return #without(list, w) < #list
end

-- The target's last used window. Already in that app: its other window, or
-- the list when there are several.
function M.go(target)
	return function()
		local here, all = hl.get_active_window(), windows_of(target)
		local rest = without(all, here)
		if #all == 0 then
			launch_alone(target)
		elseif #rest == 0 then
			return
		elseif #rest == #all or #rest == 1 then
			focus(rest[1])
		else
			list_app(target, "go", rest[1], here)
		end
	end
end

-- The same choice, for the other half of the screen.
function M.beside(target)
	return function()
		local here = anchor_window()
		if not here then
			return M.go(target)()
		end
		local all, other = windows_of(target), partner(here)
		local rest = without(all, here, other)
		if #rest == 0 then
			if contains(all, other) then
				focus(other)
			elseif #all == 0 or target.multi then
				launch_beside(target, here)
			end
		elseif #rest == #all or #rest == 1 then
			pair(here, rest[1])
		else
			list_app(target, "beside", rest[1], here, other)
		end
	end
end

-- Another window of a multi app, alone or beside.
function M.new(target, verb)
	return function()
		local here = anchor_window()
		if verb == "beside" and here then
			launch_beside(target, here)
		else
			launch_alone(target)
		end
	end
end

-- End the split, keeping this window on screen; or, alone, bring back the
-- last partner, else the window used before this one.
function M.toggle()
	local here = anchor_window()
	if not here then
		return
	end
	if partner(here) then
		return unpair(here)
	end
	local guest = find(last_partner[here.address]) or without(windows(), here)[1]
	if guest then
		pair(here, guest)
	end
end

-- End the split, keeping this window on screen. Nothing when alone.
function M.close()
	local here = anchor_window()
	if here and partner(here) then
		unpair(here)
	end
end

-- The last used window of another app, so two windows of one app never lead
-- to each other. ALT+Tab is the one that goes to any last window.
function M.last_app()
	local here = hl.get_active_window()
	local target = windows(function(w)
		return not here or w.class ~= here.class
	end)[1]
	if target then
		focus(target)
	end
end

----------------
---- EVENTS ----
----------------

-- Where a window that opened inside a split belongs: with its own app's
-- other windows, else with the split's.
local function stray_home(w, members)
	for _, m in ipairs(members) do
		if m.class == w.class then
			return home_tag(m)
		end
	end
	return members[1] and home_tag(members[1]) or "1"
end

-- A split is exactly two windows that joined it. One left alone goes home; a
-- window that merely opened there is moved out, focus with it.
local function tidy()
	local splits = {}
	for _, w in ipairs(windows(in_split)) do
		local s = splits[w.workspace.name] or { members = {}, strays = {} }
		splits[w.workspace.name] = s
		table.insert(home_tag(w) and s.members or s.strays, w)
	end
	local active = hl.get_active_window()
	for _, s in pairs(splits) do
		for _, w in ipairs(s.strays) do
			move(w, stray_home(w, s.members))
			if same(w, active) then
				focus(w)
			end
		end
		if #s.members == 1 then
			send_home(s.members[1])
			if same(s.members[1], active) then
				focus(s.members[1])
			end
		end
	end
end

-- A started app's window has shown up. Having moved on to a third window in
-- the meantime calls the split off.
local function land(w)
	if not pending then
		return
	end
	if os.time() > pending.expires then
		pending = nil
		return
	end
	if not w or not w.mapped or w.floating or not w.workspace then
		return
	end
	if has_matcher(pending.target) and not belongs(pending.target, w) then
		return
	end
	local launched = pending
	local anchor, active = find(launched.anchor), hl.get_active_window()
	if same(w, anchor) then
		return
	end
	pending = nil
	if anchor and (active == nil or same(active, w) or same(active, anchor)) then
		pair(anchor, w, launched.target.home)
	end
end

-- Hyprland is mid-change while an event runs, so the work waits a tick.
local scheduled = false
local opened = {}
local function settle()
	if scheduled then
		return
	end
	scheduled = true
	hl.timer(function()
		scheduled = false
		local addresses = opened
		opened = {}
		for _, address in ipairs(addresses) do
			land(find(address))
		end
		tidy()
	end, { timeout = 1, type = "oneshot" })
end

local function on_opened(w)
	if w and pending then
		table.insert(opened, w.address)
	end
	settle()
end

hl.on("window.open", on_opened)
-- Some windows only get the title they are known by after opening.
hl.on("window.title", function(w)
	if w and pending and pending.target.title then
		on_opened(w)
	end
end)
hl.on("window.destroy", settle)
hl.on("window.move_to_workspace", settle)

return M
