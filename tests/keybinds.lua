-- Loads keybinds.lua with a fake `hl` and prints "combo<TAB>command" for every bind that runs a command.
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
	}, { __index = dispatcher }),
	bind = function(combo, action)
		local command = type(action) == "table" and rawget(action, "command") or ""
		print(combo .. "\t" .. command)
	end,
}

package.path = arg[1]:gsub("hyprland/keybinds%.lua$", "?.lua")
dofile(arg[1])
