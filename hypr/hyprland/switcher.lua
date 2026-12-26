-- Alt+Tab through the windows of the monitor in use, from the most recent to the oldest. Letting go of Alt picks one.
-- The list lives here and qsbar only draws it, so it works with the bar closed too.
local M = {}

local windows = {}
local index = 0

-- A quick Alt+Tab is over before this and draws nothing.
local delay = 120
local shown = false
local timer

local function collect()
	local monitor = hl.get_active_monitor()
	local found = {}
	for _, w in ipairs(monitor and hl.get_windows({ monitor = monitor.name }) or {}) do
		-- The scratchpad only counts while it is open.
		if w.mapped and w.workspace and (not w.workspace.special or w.workspace.visible) then
			found[#found + 1] = {
				address = w.address:match("^0x") and w.address or ("0x" .. w.address),
				age = w.focus_history_id,
				active = w.active,
			}
		end
	end
	table.sort(found, function(a, b)
		return a.age < b.age
	end)
	return found
end

local function draw()
	local addresses = {}
	for i, w in ipairs(windows) do
		addresses[i] = w.address
	end
	shown = true
	hl.dispatch(hl.dsp.event("qsbar-switcher " .. (index - 1) .. " " .. table.concat(addresses, " ")))
end

function M.step(delta)
	return function()
		if #windows == 0 then
			windows = collect()
			if #windows == 0 then
				return
			end
			-- From the window in use, or from before the first one when it is on another monitor.
			index = windows[1].active and 1 or (delta > 0 and 0 or 1)
			timer = hl.timer(draw, { timeout = delay, type = "oneshot" })
		end
		index = (index - 1 + delta) % #windows + 1
		if shown then
			draw()
		end
	end
end

local function pick()
	local target = windows[index]
	if not target then
		return
	end
	timer:set_enabled(false)
	if shown then
		hl.dispatch(hl.dsp.event("qsbar-switcher"))
	end
	windows = {}
	shown = false
	hl.dispatch(hl.dsp.focus({ window = "address:" .. target.address }))
end

for _, alt in ipairs({ "ALT_L", "ALT_R" }) do
	hl.bind(alt, pick, { release = true, ignore_mods = true, non_consuming = true, transparent = true })
end

return M
