-- Loads quickgreet/hyprland.lua with a fake `hl` and prints the keyboard it asks Hyprland for.
hl = {
	config = function(config)
		if config.input then
			print(config.input.kb_layout .. "|" .. config.input.kb_variant)
		end
	end,
	on = function() end,
}

dofile(arg[1])
