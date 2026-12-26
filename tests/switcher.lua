-- Loads keybinds.lua with a fake `hl` that has windows, and holds Alt down: switcher.lua <keybinds.lua> <monitor in use> <windows> <keys>.
-- The windows, "a1@M1", go from the most recent to the oldest and the first one is in use. A "~" hides one in the scratchpad.
-- Prints what is drawn and what gets the focus.
local path, monitor, list, keys = table.unpack(arg)

local binds = {}
local timers = {}
local windows = {}

for word in list:gmatch("%S+") do
	local hidden, name, on = word:match("^(~?)(%w+)@(%w+)$")
	-- The newest goes last, because the real list has no order either.
	table.insert(windows, 1, {
		monitor = on,
		address = "0x" .. name,
		mapped = true,
		active = #windows == 0,
		focus_history_id = #windows,
		workspace = { special = hidden ~= "", visible = hidden == "" },
	})
end

local function dispatcher()
	return setmetatable({}, {
		__index = dispatcher,
		__call = function()
			return {}
		end,
	})
end

hl = {
	dsp = setmetatable({
		focus = function(target)
			return { line = "focus " .. tostring(target.window) }
		end,
		event = function(text)
			return { line = "event " .. text }
		end,
	}, { __index = dispatcher }),
	dispatch = function(action)
		print(action.line)
	end,
	bind = function(combo, action)
		binds[combo] = action
	end,
	timer = function(callback)
		local timer = { callback = callback, enabled = true }
		function timer:set_enabled(enabled)
			self.enabled = enabled
		end
		timers[#timers + 1] = timer
		return timer
	end,
	get_active_monitor = function()
		return { name = monitor }
	end,
	get_windows = function(filter)
		local found = {}
		for _, window in ipairs(windows) do
			if window.monitor == filter.monitor then
				found[#found + 1] = window
			end
		end
		return found
	end,
}

package.path = path:gsub("hyprland/keybinds%.lua$", "?.lua")
dofile(path)

local press = {
	tab = function()
		binds["ALT + TAB"]()
	end,
	back = function()
		binds["ALT + SHIFT + TAB"]()
	end,
	wait = function()
		for _, timer in ipairs(timers) do
			if timer.enabled then
				timer.enabled = false
				timer.callback()
			end
		end
	end,
	release = function()
		binds["ALT_L"]()
	end,
}
for key in keys:gmatch("%S+") do
	press[key]()
end
