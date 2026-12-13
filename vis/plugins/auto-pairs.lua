local pairs = { ["("] = ")", ["["] = "]", ["{"] = "}", ['"'] = '"', ["'"] = "'", ["`"] = "`" }
local insert_mode = vis.modes.INSERT
local closing = { [")"] = true, ["]"] = true, ["}"] = true }

local function escaped(file, pos)
	local end_pos = pos
	while pos > 0 do
		local length = math.min(pos, 128)
		local text = file:content(pos - length, length)
		local first = text:reverse():find("[^\\]")
		if first then return (end_pos - pos + first - 1) % 2 == 1 end
		pos = pos - length
	end
	return end_pos % 2 == 1
end

vis.events.subscribe(vis.events.INPUT, function(key)
	if not (pairs[key] or closing[key]) or vis.mode ~= insert_mode then return end
	local win = vis.win
	if #win.selections ~= 1 then return end
	local file, cursor = win.file, win.selection
	local pos = cursor.pos
	if not pos then return end
	local around = file:content(math.max(0, pos - 1), pos > 0 and 2 or 1) or ""
	local previous = pos > 0 and around:sub(1, 1) or ""
	if previous == "\\" and escaped(file, pos) then return end
	local next_char = around:sub(#previous + 1)
	local quote = pairs[key] == key
	if (quote or closing[key]) and next_char == key then
		cursor.pos = pos + 1
		return true
	end
	if not pairs[key] or next_char:match("[%w_\128-\255]") then return end
	if quote and previous:match("[%w_\128-\255]") then return end
	file:insert(pos, key .. pairs[key])
	cursor.pos = pos + 1
	return true
end)

vis:map(insert_mode, "<Backspace>", function()
	local win = vis.win
	local file, pos = win.file, win.selection.pos
	if #win.selections == 1 and pos and pos > 0 and pos < file.size then
		local text = file:content(math.max(0, pos - 2), math.min(pos + 1, 3))
		local paired = pairs[text:sub(-2, -2)] == text:sub(-1)
		if paired and (text:sub(-3, -3) ~= "\\" or not escaped(file, pos - 1)) then
			file:delete(pos - 1, 2)
			win.selection.pos = pos - 1
			return
		end
	end
	vis:feedkeys("<vis-delete-char-prev>")
end, "Delete an empty pair or the previous character")
