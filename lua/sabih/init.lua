local M = {}

-- ──────────────────────────────────────────────────────────────
-- Config
-- ──────────────────────────────────────────────────────────────

local EXT_LANG = {
	js = "js",
	jsx = "jsx",
	ts = "ts",
	tsx = "tsx",
	html = "html",
	css = "css",
	rs = "rust",
	c = "c",
	h = "c",
	lua = "lua",
	md = ".md"
}

local PATTERNS = {
	{ tag = "TODO",     pat = "TODO" },
	{ tag = "FIXME",    pat = "FIXME" },
	{ tag = "CHECKBOX", pat = "%- %[ %]" },
}

-- ──────────────────────────────────────────────────────────────
-- Scanning
-- ──────────────────────────────────────────────────────────────

local function detect_lang(file)
	local ext = file:match("%.([%a%d]+)$")
	return ext and EXT_LANG[ext] or nil
end

local function map_data(file, dir, data)
	local lang = detect_lang(file)
	if not lang then
		return
	end

	local full_path = dir .. "/" .. file
	local ok, lines = pcall(vim.fn.readfile, full_path)
	if not ok then
		return
	end

	for index, value in ipairs(lines) do
		local lower = string.lower(value)
		for _, p in ipairs(PATTERNS) do
			local find = string.find(lower, string.lower(p.pat))
			if find then
				table.insert(data, {
					path = full_path,
					file_name = file,
					lang = lang,
					tag = p.tag,
					col_idx = find - 1,
					row = index,
					text = vim.trim(value),
				})
				break -- only tag a line once, first match wins
			end
		end
	end
end

local function get_files(dir, data)
	data = data or {}
	for _, file in ipairs(vim.fn.readdir(dir)) do
		if vim.startswith(file, ".") or file == "node_modules" or file == "target" then
			goto continue
		end
		local full_path = dir .. "/" .. file
		if vim.fn.isdirectory(full_path) == 0 then
			map_data(file, dir, data)
		else
			get_files(full_path, data)
		end
		::continue::
	end
	return data
end

-- ──────────────────────────────────────────────────────────────
-- Picker UI
-- ──────────────────────────────────────────────────────────────

local function fmt_entry(item)
	return string.format("[%s] %s:%d  %s", item.tag, item.file_name, item.row, item.text)
end
-- ──────────────────────────────────────────────────────────────
-- Theming
-- ──────────────────────────────────────────────────────────────
-- Define our own highlight groups linked to standard groups that every
-- colorscheme sets. Re-running this on ColorScheme keeps it in sync when
-- the user switches themes mid-session.
local function setup_highlights()
	local link = vim.api.nvim_set_hl
	link(0, "ToodleNormal", { link = "NormalFloat", default = true })
	link(0, "ToodleBorder", { link = "FloatBorder", default = true })
	link(0, "ToodleTitle", { link = "FloatTitle", default = true })
	link(0, "ToodleCursorLine", { link = "PmenuSel", default = true })
	link(0, "ToodleMatchLine", { link = "CursorLine", default = true })
end

setup_highlights()
vim.api.nvim_create_autocmd("ColorScheme", {
	callback = setup_highlights,
})

-- winhighlight string shared by all three floating windows so border/title/
-- background all track the active colorscheme instead of editor defaults
local FLOAT_WINHL =
"Normal:ToodleNormal,FloatBorder:ToodleBorder,FloatTitle:ToodleTitle,CursorLine:ToodleCursorLine"

local function open_picker(all_items, origin_win)
	local width = math.floor(vim.o.columns * 0.9)
	local height = math.floor(vim.o.lines * 0.8)
	local list_w = math.floor(width * 0.45)
	local preview_w = width - list_w - 1
	local row0 = math.floor((vim.o.lines - height) / 2)
	local col0 = math.floor((vim.o.columns - width) / 2)

	local prompt_buf = vim.api.nvim_create_buf(false, true)
	local list_buf = vim.api.nvim_create_buf(false, true)
	local preview_buf = vim.api.nvim_create_buf(false, true)

	vim.bo[prompt_buf].buftype = "prompt"
	vim.fn.prompt_setprompt(prompt_buf, "> ")

	local prompt_win = vim.api.nvim_open_win(prompt_buf, true, {
		relative = "editor",
		row = row0,
		col = col0,
		width = width,
		height = 1,
		style = "minimal",
		border = "rounded",
		title = " Search  (C-t: tag filter, C-l: lang filter, C-j/k: move, Enter: go, Esc: quit) ",
		title_pos = "left",
	})

	local list_win = vim.api.nvim_open_win(list_buf, false, {
		relative = "editor",
		row = row0 + 3,
		col = col0,
		width = list_w,
		height = height - 4,
		style = "minimal",
		border = "rounded",
		title = " Results ",
		title_pos = "left",
	})

	local preview_win = vim.api.nvim_open_win(preview_buf, false, {
		relative = "editor",
		row = row0 + 3,
		col = col0 + list_w + 2,
		width = preview_w,
		height = height - 4,
		style = "minimal",
		border = "rounded",
		title = " Preview ",
		title_pos = "left",
	})

	vim.wo[list_win].cursorline = true

	local state = {
		tag_filter = nil,
		lang_filter = nil,
		filtered = all_items,
		sel = 1,
	}

	local function get_query()
		local line = vim.api.nvim_buf_get_lines(prompt_buf, 0, 1, false)[1] or ""
		return line:gsub("^> ", "")
	end

	local function close_all()
		for _, w in ipairs({ prompt_win, list_win, preview_win }) do
			if vim.api.nvim_win_is_valid(w) then
				vim.api.nvim_win_close(w, true)
			end
		end
	end

	local function update_preview()
		local item = state.filtered[state.sel]
		if not item then
			vim.api.nvim_buf_set_lines(preview_buf, 0, -1, false, {})
			return
		end
		local ok, lines = pcall(vim.fn.readfile, item.path)
		if not ok then return end
		vim.api.nvim_buf_set_lines(preview_buf, 0, -1, false, lines)

		local ft = vim.filetype.match({ filename = item.path })
		if ft then vim.bo[preview_buf].filetype = ft end

		if vim.api.nvim_win_is_valid(preview_win) then
			vim.api.nvim_win_set_cursor(preview_win, { item.row, 0 })
			vim.api.nvim_win_call(preview_win, function()
				vim.cmd("normal! zz")
			end)
		end

		vim.api.nvim_buf_clear_namespace(preview_buf, -1, 0, -1)
		vim.api.nvim_buf_add_highlight(preview_buf, -1, "Visual", item.row - 1, 0, -1)
	end

	local function refresh()
		local items = all_items

		if state.tag_filter then
			local out = {}
			for _, it in ipairs(items) do
				if it.tag == state.tag_filter then table.insert(out, it) end
			end
			items = out
		end

		if state.lang_filter then
			local out = {}
			for _, it in ipairs(items) do
				if it.lang == state.lang_filter then table.insert(out, it) end
			end
			items = out
		end

		local query = string.lower(get_query())
		if query ~= "" then
			local display = {}
			local keys = {}
			for _, it in ipairs(items) do
				local k = string.lower(fmt_entry(it)) .. " ::" .. it.path .. ":" .. it.row .. ":" .. it.col_idx
				display[k] = it
				table.insert(keys, k)
			end
			local matched = vim.fn.matchfuzzy(keys, query)
			local out = {}
			for _, k in ipairs(matched) do
				table.insert(out, display[k])
			end
			items = out
		end

		state.filtered = items
		if #items == 0 then
			state.sel = 0
		else
			state.sel = math.min(math.max(state.sel, 1), #items)
		end

		local lines = {}
		for _, it in ipairs(items) do
			table.insert(lines, fmt_entry(it))
		end
		if #lines == 0 then lines = { "-- no matches --" } end
		vim.api.nvim_buf_set_lines(list_buf, 0, -1, false, lines)

		if state.sel > 0 then
			vim.api.nvim_win_set_cursor(list_win, { state.sel, 0 })
		end

		local title = string.format(
			" Results  [tag:%s lang:%s]  (%d/%d) ",
			state.tag_filter or "all", state.lang_filter or "all",
			#state.filtered, #all_items
		)
		vim.api.nvim_win_set_config(list_win, { title = title, title_pos = "left" })

		update_preview()
	end

	local function move(delta)
		if #state.filtered == 0 then return end
		state.sel = ((state.sel - 1 + delta) % #state.filtered) + 1
		vim.api.nvim_win_set_cursor(list_win, { state.sel, 0 })
		update_preview()
	end

	local function cycle_tag_filter()
		local tags = { nil, "TODO", "FIXME", "CHECKBOX" }
		local cur_idx = 1
		for i, t in ipairs(tags) do
			if t == state.tag_filter then cur_idx = i end
		end
		state.tag_filter = tags[(cur_idx % #tags) + 1]
		refresh()
	end

	local function cycle_lang_filter()
		local langs = { nil }
		local seen = {}
		for _, it in ipairs(all_items) do
			if not seen[it.lang] then
				seen[it.lang] = true
				table.insert(langs, it.lang)
			end
		end
		local cur_idx = 1
		for i, l in ipairs(langs) do
			if l == state.lang_filter then cur_idx = i end
		end
		state.lang_filter = langs[(cur_idx % #langs) + 1]
		refresh()
	end

	local function goto_selected()
		local item = state.filtered[state.sel]
		if not item then return end
		close_all()
		vim.api.nvim_set_current_win(origin_win)
		vim.cmd("edit " .. vim.fn.fnameescape(item.path))
		vim.api.nvim_win_set_cursor(0, { item.row, item.col_idx })
		vim.cmd("normal! zz")
	end

	local opts = { buffer = prompt_buf, nowait = true }

	vim.keymap.set("i", "<CR>", goto_selected, opts)
	vim.keymap.set({ "i", "n" }, "<Esc>", close_all, opts)
	vim.keymap.set("n", "q", close_all, opts)
	vim.keymap.set({ "i", "n" }, "<C-j>", function() move(1) end, opts)
	vim.keymap.set({ "i", "n" }, "<Down>", function() move(1) end, opts)
	vim.keymap.set({ "i", "n" }, "<C-k>", function() move(-1) end, opts)
	vim.keymap.set({ "i", "n" }, "<Up>", function() move(-1) end, opts)
	vim.keymap.set({ "i", "n" }, "<C-t>", cycle_tag_filter, opts)
	vim.keymap.set({ "i", "n" }, "<C-l>", cycle_lang_filter, opts)

	vim.api.nvim_create_autocmd("TextChangedI", {
		buffer = prompt_buf,
		callback = refresh,
	})

	refresh()
	vim.cmd("startinsert!")
end

-- ──────────────────────────────────────────────────────────────
-- Setup
-- ──────────────────────────────────────────────────────────────

function M.setup()
	vim.api.nvim_create_user_command("Sabih", function()
		local all_items = get_files(vim.fn.getcwd())
		if #all_items == 0 then
			vim.notify("No TODO/FIXME/checkbox items found", vim.log.levels.INFO)
			return
		end
		open_picker(all_items, vim.api.nvim_get_current_win())
	end, {})
end

return M
