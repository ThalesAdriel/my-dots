local styles = {}

local function channel(value)
	if value < 48 then return 0 end
	return math.max(1, (value - 35) // 40)
end

local function palette(hex)
	if #hex <= 4 then hex = hex:gsub(".", "%0%0") end
	local r, g, b = tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
	local color = 16 + 36 * channel(r) + 6 * channel(g) + channel(b)
	if r == g and g == b and r >= 4 and r < 247 then
		color = 232 + math.min(23, (r - 3) // 10)
	end
	return color, r * 299 + g * 587 + b * 114 >= 140000 and 0 or 15
end

local previous, spans
local function scan(text)
	local result = {}
	local from = 1
	while true do
		local pos = text:find("#", from, true)
		if not pos then break end
		local after = text:find("[^%x]", pos + 1) or #text + 1
		from = after
		local n = after - pos - 1
		if (n == 3 or n == 4 or n == 6 or n == 8) and not text:find("^[%w_]", after) then
			local bg, fg = palette(text:sub(pos + 1, after - 1))
			if not styles[bg] then
				local id = vis.ui:style_push()
				if not id then break end
				vis.ui:style_define(id, ("back:%d,fore:%d"):format(bg, fg))
				styles[bg] = id
			end
			result[#result + 1] = {styles[bg], pos - 1, after - 2}
		end
	end
	return result
end

vis.events.subscribe(vis.events.WIN_HIGHLIGHT, function(win)
	local view = win.viewport.bytes
	if not view then return end
	local start = math.max(0, view.start - 9)
	local text = win.file:content(start, math.min(win.file.size, view.finish + 10) - start)
	if previous ~= text then
		previous, spans = text, scan(text)
	end
	for _, span in ipairs(spans) do
		win:style(span[1], start + span[2], start + span[3])
	end
end)
