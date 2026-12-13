local function ensure_parent(path)
	local dir = path:match("^(.+)/[^/]+$")
	if not dir then return end
	local handle, _, errno = io.open(dir .. "/.", "r")
	if handle then
		handle:close()
	elseif errno == 2 then
		local quoted = "'" .. dir:gsub("'", "'\\''") .. "'"
		if not os.execute("exec mkdir -p -- " .. quoted) then
			vis:info("Cannot create directory: " .. dir)
			return false
		end
	end
end

vis.events.subscribe(vis.events.INIT, function()
	local args = io.open("/proc/self/cmdline", "rb")
	if not args then return end
	local data = args:read("a")
	args:close()
	local literal = false
	local paths = data:gmatch("[^%z]+")
	paths()
	for path in paths do
		if not literal and path == "--" then
			literal = true
		elseif literal or not path:match("^[+-]") then
			ensure_parent(path)
		end
	end
end)

vis.events.subscribe(vis.events.FILE_SAVE_PRE, function(file, path)
	if path then return ensure_parent(path) end
end)
