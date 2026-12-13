local cache, index = nil, 1
local word = "[%w_\128-\255]"

local function search(file, pos, prefix)
	local start = math.max(0, pos - 65536)
	local text = file:content(start, math.min(file.size - start, 131072))
	local matches, seen = {}, {}
	local starts_word = "^" .. word
	local from = 1
	while true do
		local first, last = text:find(prefix, from, true)
		if not first then break end
		from = last + 1
		if (first == 1 and start == 0) or (first > 1 and not text:find(starts_word, first - 1)) then
			local finish = text:find("[^%w_\128-\255]", from) or #text + 1
			from = finish
			if finish > last + 1 and finish - first <= 80 and (finish <= #text or start + #text == file.size) then
				local candidate = text:sub(first, finish - 1)
				if not seen[candidate] and utf8.len(candidate) then
					seen[candidate] = true
					matches[#matches + 1] = candidate
					if #matches == 50 then break end
				end
			end
		end
	end
	return matches
end

local function suggestions(win)
	if vis.mode ~= vis.modes.INSERT or win ~= vis.win or #win.selections ~= 1 then return end
	local file, pos = win.file, win.selection.pos
	if not pos or pos < 2 or (file:content(pos, 1) or ""):match(word) then return end
	local length = math.min(pos, 128)
	local prefix = file:content(pos - length, length):match("(" .. word .. "+)$")
	if not prefix or #prefix >= 80 or prefix:match("^%d") or (utf8.len(prefix) or 0) < 2 then return end
	local start = pos - #prefix
	local matches
	if cache and cache.file == file and cache.start == start and cache.size == file.size - #prefix
		and prefix:sub(1, #cache.prefix) == cache.prefix then
		if prefix == cache.prefix then
			matches = cache.matches
		elseif #cache.matches < 50 then
			matches = {}
			for _, candidate in ipairs(cache.matches) do
				if #candidate > #prefix and candidate:sub(1, #prefix) == prefix then
					matches[#matches + 1] = candidate
				end
			end
		end
	end
	if not matches then matches = search(file, pos, prefix) end
	if not cache or matches ~= cache.matches then
		cache = {file = file, start = start, size = file.size - #prefix, prefix = prefix, matches = matches}
		index = 1
	end
	if #matches == 0 then return end
	return matches, prefix
end

vis.events.subscribe(vis.events.WIN_STATUS, function(win)
	if vis.mode ~= vis.modes.INSERT then
		cache = nil
		return
	end
	local matches = suggestions(win)
	if matches then
		win:status(" INSERT » " .. matches[index] .. " ", (" %d/%d  Tab: accept  Shift+Tab: next "):format(index, #matches))
	end
end)

vis:map(vis.modes.INSERT, "<Tab>", function()
	local win = vis.win
	local matches, prefix = suggestions(win)
	if not matches then
		vis:feedkeys("<vis-insert-tab>")
		return
	end
	local pos = win.selection.pos
	local suffix = matches[index]:sub(#prefix + 1)
	win.file:insert(pos, suffix)
	win.selection.pos = pos + #suffix
	cache = nil
end, "Accept completion or insert a tab")

vis:map(vis.modes.INSERT, "<S-Tab>", function()
	local matches = suggestions(vis.win)
	if matches then index = index % #matches + 1 end
end, "Select the next completion")
