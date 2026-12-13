local terminal = io.open("/dev/tty", "w")
if not terminal then return end

local ui, insert_mode = vis.ui, vis.modes.INSERT
local previous
local function cursor(sequence)
	terminal:write(sequence)
	terminal:flush()
end

vis.events.subscribe(vis.events.WIN_HIGHLIGHT, function()
	local insert = vis.mode == insert_mode
	if previous == insert then return end
	previous = insert
	ui:style_define(ui.style_ids.CURSOR_PRIMARY, insert and "keep_attribute" or vis.lexers.STYLE_CURSOR_PRIMARY)
	ui:style_define(ui.style_ids.SELECTION, insert and "keep_attribute" or vis.lexers.STYLE_SELECTION)
	cursor(insert and "\27[6 q\27[?25h" or "\27[?25l\27[2 q")
end)

vis.events.subscribe(vis.events.QUIT, function()
	cursor("\27[0 q\27[?25h")
	terminal:close()
end)
