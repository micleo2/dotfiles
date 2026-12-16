-- Going to windows and putting them side by side, by app.
--
-- A target is an app: how its windows are recognised and how to start one.
--   name       label, also the window list's header
--   class      window class, whole, any case
--   prefix     start of the window class (web apps)
--   title      start of the window title
--   not_title  starts of titles; a window with one of them is not this app
--   launch     command that opens a window
--   multi      launching again opens another window
--   workspace  where its windows live, when not on one named after the app
-- A window is the app's when all of class, prefix and title that are given
-- match. With none of them the app is started every time.
--
-- Every app has a workspace to itself, or shares one by name (M.place).
--
-- Any other app is a guest (M.place_guests): it has no letter, so it gets a
-- number, the lowest free one when its first window opens, until its last one
-- closes. Its windows carry the number as a guest-<n> tag, which is where the
-- bar reads it and what keeps it across a config reload.
--
-- A split is two tiled windows alone on a workspace named split-<n>. Each
-- carries a home-<workspace> tag, where it goes when the split ends; the tags
-- live in Hyprland, so splits outlast a config reload. Whatever leaves one
-- window in a split, or a third, is put right by `tidy`.
local M = {}

local SPLIT = "split-"
local MAX_SPLITS = 9
local MAX_GUESTS = 9
-- How long a started app has to show its window and still land beside.
local LAUNCH_SECONDS = 30

for i = 1, MAX_SPLITS do
	hl.workspace_rule({ workspace = "name:" .. SPLIT .. i, layout = "master" })
end

-- Addresses, so a closed window is just one that is no longer found.
local last_partner = {}
-- {anchor, target, expires}: the launch that should land beside.
local pending
-- {target, workspace, rule} for each app given a workspace.
local placed = {}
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

-- Tiled windows matching `keep`, or floating ones too, last focused first.
local function windows(keep, floating_too)
	local found = {}
	for _, w in ipairs(hl.get_windows()) do
		if w.mapped and (floating_too or not w.floating) and w.workspace and not w.workspace.special and (not keep or keep(w)) then
			table.insert(found, w)
		end
	end
	table.sort(found, function(a, b)
		return a.focus_history_id < b.focus_history_id
	end)
	return found
end

-- What follows `prefix` in the window's tag that starts with it. A tag set at
-- runtime may be listed with a trailing "*".
local function tag_value(w, prefix)
	local tags = type(w.tags) == "table" and w.tags or { w.tags }
	for _, tag in ipairs(tags) do
		tag = tostring(tag):gsub("%*$", "")
		if tag:sub(1, #prefix) == prefix then
			return tag:sub(#prefix + 1)
		end
	end
end

local function home_tag(w)
	return tag_value(w, "home-")
end

local function guest_number(w)
	return tonumber(tag_value(w, "guest-") or "")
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
	local function starts(text, start)
		return text:sub(1, #start) == start
	end
	for _, start in ipairs(target.not_title or {}) do
		if starts(title, start) then
			return false
		end
	end
	return (target.class or target.prefix or target.title) ~= nil
		and (not target.class or class == target.class:lower())
		and (not target.prefix or starts(class, target.prefix:lower()))
		and (not target.title or starts(title, target.title))
end

local function has_matcher(target)
	return (target.class or target.prefix or target.title) ~= nil
end

-- The workspace of the app `w` is a window of, if it has one.
local function own_workspace(w)
	for _, p in ipairs(placed) do
		if belongs(p.target, w) then
			return p.workspace
		end
	end
end

local function windows_of(target)
	return windows(function(w)
		return belongs(target, w)
	end, target.floating)
end

-- How a dispatcher or a rule refers to a workspace by its name.
function M.selector(workspace_name)
	return workspace_name:find("^%d+$") and workspace_name or ("name:" .. workspace_name)
end
local selector = M.selector

local function quote(text)
	return (text:gsub("[^%w%s_-]", "\\%0"))
end

-- Have the app's windows open on its own workspace. Floating ones stay where
-- they were opened; `float` only knows a window's own wish, so windows that a
-- rule makes float have to be told apart by not_title.
function M.place(target)
	if not has_matcher(target) then
		return
	end
	local match = { float = false }
	if target.class then
		match.class = "(?i:" .. quote(target.class) .. ")"
	elseif target.prefix then
		match.class = "(?i:" .. quote(target.prefix) .. ").*"
	end
	if target.title then
		match.title = quote(target.title) .. ".*"
	elseif target.not_title then
		local starts = {}
		for i, start in ipairs(target.not_title) do
			starts[i] = quote(start)
		end
		match.title = "negative:(" .. table.concat(starts, "|") .. ").*"
	end
	local workspace = target.workspace or target.name
	table.insert(placed, {
		target = target,
		workspace = workspace,
		rule = hl.window_rule({ match = match, workspace = selector(workspace) }),
	})
end

-- Everything without a place goes on `other`, or on `games` when its class
-- matches one of the regexes. Games are apart from the rest, Steam included,
-- because going to another window on its workspace can end a fullscreen. Call
-- this after every M.place.
function M.place_guests(games)
	local known = { "", table.unpack(games) }
	for _, p in ipairs(placed) do
		if p.target.class then
			table.insert(known, quote(p.target.class))
		elseif p.target.prefix then
			table.insert(known, quote(p.target.prefix) .. ".*")
		end
	end
	hl.window_rule({
		match = { class = "(?i:" .. table.concat(games, "|") .. ")", float = false },
		workspace = selector("games"),
	})
	hl.window_rule({
		match = { class = "negative:(?i:" .. table.concat(known, "|") .. ")", float = false },
		workspace = selector("other"),
	})
end

-- A guest by class alone: a floating kitty is still kitty, not a guest.
local function is_guest(w)
	local class = (w.class or ""):lower()
	if class == "" then
		return false
	end
	for _, p in ipairs(placed) do
		local t = p.target
		if
			(t.class and class == t.class:lower())
			or (t.prefix and class:sub(1, #t.prefix) == t.prefix:lower())
		then
			return false
		end
	end
	return true
end

-- Names of the workspaces apps were given, for monitor rules.
function M.workspaces()
	local names, seen = { "games", "other" }, { games = true, other = true }
	for _, p in ipairs(placed) do
		if not seen[p.workspace] then
			seen[p.workspace] = true
			table.insert(names, p.workspace)
		end
	end
	return names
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

-- Number the guests that have none yet, in the order they opened.
local function number_guests()
	local guests = windows(is_guest, true)
	table.sort(guests, function(a, b)
		return tonumber(a.stable_id, 16) < tonumber(b.stable_id, 16)
	end)
	local number_of, taken = {}, {}
	for _, w in ipairs(guests) do
		local n = guest_number(w)
		if n then
			number_of[w.class], taken[n] = n, true
		end
	end
	for _, w in ipairs(guests) do
		if not number_of[w.class] then
			for n = 1, MAX_GUESTS do
				if not taken[n] then
					number_of[w.class], taken[n] = n, true
					break
				end
			end
		end
		if number_of[w.class] and not guest_number(w) then
			tag(w, "+guest-" .. number_of[w.class])
		end
	end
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
local function pair(anchor, guest)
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
	-- A guest just started opened on the anchor's workspace, not its own.
	local anchor_home = home_tag(anchor) or anchor.workspace.name
	local home = own_workspace(guest) or (in_split(guest) and anchor_home or guest.workspace.name)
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

local function set_rule(target, enabled)
	for _, p in ipairs(placed) do
		if p.target == target then
			p.rule:set_enabled(enabled)
		end
	end
end

local function stop_waiting()
	if pending then
		set_rule(pending.target, true)
		pending = nil
	end
end

local function launch_alone(target)
	stop_waiting()
	launch(target)
end

-- The app's rule is off meanwhile: its window would show its own workspace
-- for a moment before joining the split.
local function launch_beside(target, anchor)
	stop_waiting()
	local wait = { anchor = anchor.address, target = target, expires = os.time() + LAUNCH_SECONDS }
	pending = wait
	set_rule(target, false)
	hl.timer(function()
		if pending == wait then
			stop_waiting()
		end
	end, { timeout = LAUNCH_SECONDS * 1000, type = "oneshot" })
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

local function guest(n)
	local w = windows(function(o)
		return guest_number(o) == n
	end, true)[1]
	return w and { name = M.guest_name(n), class = w.class, floating = true }
end

-- What to call guest `n` in a menu, or nil when there is none. Steam games
-- have only an id for a class, but their title is the name.
function M.guest_name(n)
	local w = windows(function(o)
		return guest_number(o) == n
	end, true)[1]
	if w then
		local name = w.class:find("^steam_app_") and w.title or w.class:match("[^.]+$")
		return name:lower():sub(1, 12)
	end
end

function M.go_guest(n)
	return function()
		local target = guest(n)
		if target then
			M.go(target)()
		end
	end
end

-- A floating window has no half to give, so only its tiled ones count.
function M.beside_guest(n)
	return function()
		local target = guest(n)
		if target then
			target.floating = false
			if #windows_of(target) > 0 then
				M.beside(target)()
			end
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

-- Where a window that opened inside a split belongs: on its app's workspace,
-- else with that app's other windows, else with the split's.
local function stray_home(w, members)
	local own = own_workspace(w)
	if own then
		return own
	end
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
		return stop_waiting()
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
	stop_waiting()
	if anchor and (active == nil or same(active, w) or same(active, anchor)) then
		pair(anchor, w)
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
		number_guests()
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
-- An app's last window takes its workspace's reason to be on screen with it.
hl.on("window.destroy", function()
	settle()
	hl.timer(function()
		if not hl.get_active_window() then
			M.last_app()
		end
	end, { timeout = 5, type = "oneshot" })
end)
hl.on("window.move_to_workspace", settle)
hl.on("window.class", settle)
-- A reload starts with the tags already there, but perhaps not on everything.
settle()

return M
