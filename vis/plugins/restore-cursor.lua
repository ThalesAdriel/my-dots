local state = os.getenv("XDG_STATE_HOME") or os.getenv("HOME") .. "/.local/state"
local directory = state .. "/vis/cursors"

local restored = setmetatable({}, {__mode = "k"})

local function location(path)
	local hash = 5381
	for i = 1, #path do
		hash = hash * 33 + path:byte(i)
	end
	return directory .. "/" .. string.format("%016x", hash)
end

vis.events.subscribe(vis.events.WIN_OPEN, function(win)
	local path = win.file.path
	if not path or win.file.size == 0 then return end
	local handle = io.open(location(path), "r")
	if not handle then return end
	local line, col = (handle:read("l") or ""):match("^(%d+) (%d+)$")
	local saved = handle:read("a")
	handle:close()
	if line and saved == path then
		line, col = tonumber(line), tonumber(col)
		win.selection:to(line, col)
		restored[win] = {path = path, line = line, col = col}
	end
end)

vis.events.subscribe(vis.events.WIN_CLOSE, function(win)
	local path = win.file.path
	if not path or win.file.modified then return end
	if win.file.size == 0 then
		os.remove(location(path))
		return
	end
	local cursor, last = win.selection, restored[win]
	if last and last.path == path and cursor.line == last.line and cursor.col == last.col then return end
	local target = location(path)
	local handle, _, errno = io.open(target, "w")
	if not handle and errno == 2 then
		local quoted = "'" .. directory:gsub("'", "'\\''") .. "'"
		if not os.execute("exec mkdir -p -m 700 -- " .. quoted) then return end
		handle = io.open(target, "w")
	end
	if not handle then return end
	handle:write(cursor.line, " ", cursor.col, "\n", path)
	handle:close()
end)
