local style, previous, previous_target, positions
local word = "[%w_\128-\255]"

vis.events.subscribe(vis.events.WIN_HIGHLIGHT, function(win)
	if win ~= vis.win or vis.mode ~= vis.modes.NORMAL then return end
	local view, pos = win.viewport.bytes, win.selection.pos
	if not view or not pos or pos >= win.file.size then return end
	local start = math.max(0, view.start - 129)
	local text = win.file:content(start, math.min(win.file.size, view.finish + 129) - start)
	local cursor = pos - start + 1
	if not text:sub(cursor, cursor):match(word) then return end
	local left = text:sub(math.max(1, cursor - 128), cursor):match(word .. "+$")
	local right = text:sub(cursor + 1, cursor + 128):match("^" .. word .. "*")
	local target = left .. right
	if #target > 128 then return end
	if not style then
		style = vis.ui:style_push()
		if not style then return end
		vis.ui:style_define(style, "underlined,keep_attribute")
	end
	if previous ~= text or previous_target ~= target then
		previous, previous_target, positions = text, target, {}
		for first in text:gmatch("()%f" .. word .. target .. "%f[^%w_\128-\255]") do
			positions[#positions + 1] = first
		end
	end
	for _, first in ipairs(positions) do
		win:style(style, start + first - 1, start + first + #target - 2)
	end
end)
