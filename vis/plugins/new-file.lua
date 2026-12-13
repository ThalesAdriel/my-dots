vis.events.subscribe(vis.events.WIN_OPEN, function(win)
	local file = win.file
	if file.size ~= 0 or file.modified then return end
	local path = file.path or file.name
	if not path then return end

	local handle, _, errno = io.open(path, "r")
	if handle then
		handle:close()
	elseif errno == 2 then
		vis:info("[New File] Use :w to save or :wq to save and quit.")
	end
end)
