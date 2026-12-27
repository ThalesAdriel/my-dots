-- Loads keybinds.lua with a fake `hl` and prints "combo<TAB>command" for every bind that runs a command, or the shortcut of the bar it presses.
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
		exec_cmd = function(command)
			return { command = command }
		end,
		global = function(name)
			return { command = "global " .. name }
		end,
	}, { __index = dispatcher }),
	bind = function(combo, action)
		local command = type(action) == "table" and rawget(action, "command") or ""
		print(combo .. "\t" .. command)
	end,
}

dofile(arg[1])
