-- Home screen when Neovim starts with no file.
-- :ThiranHome opens it again.
--
-- The word thiran is the mark. A short facts line sits under the menu.
-- The credit stays on the last line.

local M = {}

local function glyph(code)
	return vim.fn.nr2char(code)
end

local ACTIONS = {
	{
		key = "f",
		icon = glyph(0xF002),
		label = "Find file",
		run = function()
			require("telescope.builtin").find_files()
		end,
	},
	{
		key = "n",
		icon = glyph(0xF0214),
		label = "New file",
		run = function()
			vim.cmd("enew")
		end,
	},
	{
		key = "r",
		icon = glyph(0xF1DA),
		label = "Recent files",
		run = function()
			require("telescope.builtin").oldfiles()
		end,
	},
	{
		key = "g",
		icon = glyph(0xF06D4),
		label = "Find text",
		run = function()
			require("telescope.builtin").live_grep()
		end,
	},
	{
		key = "b",
		icon = glyph(0xEB7F),
		label = "Buffers",
		run = function()
			require("telescope.builtin").buffers()
		end,
	},
	{
		key = "e",
		icon = glyph(0xF024B),
		label = "Explorer",
		run = function()
			vim.cmd("Neotree toggle reveal")
		end,
	},
	{
		key = "y",
		icon = glyph(0xF07C),
		label = "Yazi",
		run = function()
			require("lazy").load({ plugins = { "yazi.nvim" } })
			vim.cmd("Yazi cwd")
		end,
	},
	{
		key = "h",
		icon = glyph(0xF059),
		label = "Help",
		run = function()
			require("telescope.builtin").help_tags()
		end,
	},
	{
		key = "l",
		icon = glyph(0xF04B2),
		label = "Lazy",
		run = function()
			vim.cmd("Lazy")
		end,
	},
	{
		key = "s",
		icon = glyph(0xF013),
		label = "Setup",
		run = function()
			vim.cmd("ThiranSetup")
		end,
	},
	{
		key = "q",
		icon = glyph(0xF0206),
		label = "Quit",
		run = function()
			vim.cmd("confirm qa")
		end,
	},
}

local function palette()
	local ok, colors = pcall(require, "thiran.theme.palette")
	if ok then
		return colors
	end
end

local function paint()
	local p = palette()
	local function hi(name, value)
		vim.api.nvim_set_hl(0, name, value)
	end
	if not p then
		hi("ThiranDashMark", { link = "Title" })
		hi("ThiranDashRule", { link = "Comment" })
		hi("ThiranDashSub", { link = "Comment" })
		hi("ThiranDashIcon", { link = "Title" })
		hi("ThiranDashIconOn", { link = "Title" })
		hi("ThiranDashKey", { link = "Title" })
		hi("ThiranDashKeyOn", { link = "Title" })
		hi("ThiranDashLabel", { link = "Normal" })
		hi("ThiranDashLabelOn", { link = "Visual" })
		hi("ThiranDashOn", { link = "Visual" })
		hi("ThiranDashCursor", { link = "Visual" })
		hi("ThiranDashMeta", { link = "Comment" })
		hi("ThiranDashCredit", { link = "Comment" })
		return
	end
	hi("ThiranDashMark", { fg = p.accent })
	hi("ThiranDashShade", { fg = p.recessed })
	hi("ThiranDashIcon", { fg = p.accent })
	hi("ThiranDashIconOn", { fg = p.accent, bg = p.hover })
	hi("ThiranDashKey", { fg = p.accent })
	hi("ThiranDashKeyOn", { fg = p.accent, bg = p.hover })
	hi("ThiranDashLabel", { fg = p.text })
	hi("ThiranDashLabelOn", { fg = p.bright, bg = p.hover })
	hi("ThiranDashOn", { fg = p.bright, bg = p.hover })
	hi("ThiranDashCursor", { fg = p.hover, bg = p.hover })
	hi("ThiranDashMeta", { fg = p.faint })
	hi("ThiranDashCredit", { fg = p.recessed })
end

-- Block letters for the wordmark.
local GLYPHS = {
	t = {
		"######",
		"  ##  ",
		"  ##  ",
		"  ##  ",
		"  ##  ",
		"  ##  ",
	},
	h = {
		"##  ##",
		"##  ##",
		"######",
		"##  ##",
		"##  ##",
		"##  ##",
	},
	i = {
		"######",
		"  ##  ",
		"  ##  ",
		"  ##  ",
		"  ##  ",
		"######",
	},
	r = {
		"##### ",
		"##   #",
		"##### ",
		"## #  ",
		"##  # ",
		"##   #",
	},
	a = {
		" #### ",
		"#    #",
		"######",
		"#    #",
		"#    #",
		"#    #",
	},
	n = {
		"##  ##",
		"### ##",
		"## ###",
		"##  ##",
		"##  ##",
		"##  ##",
	},
}

local WORD = { "t", "h", "i", "r", "a", "n" }

local branch_cache = {}

local function display_width(text)
	return vim.fn.strdisplaywidth(text)
end

local function span_width(spans)
	local width = 0
	for _, span in ipairs(spans) do
		width = width + display_width(span.text)
	end
	return width
end

local function wordmark()
	local glyph_w = #GLYPHS.t[1]
	local glyph_h = #GLYPHS.t
	local scale, gap = 1, 2
	local rows = glyph_h
	local cols = glyph_w * #WORD + gap * (#WORD - 1)
	local cells = {}
	for row = 1, rows do
		cells[row] = {}
	end

	local origin = 1
	for _, letter in ipairs(WORD) do
		local glyph = GLYPHS[letter]
		for row = 1, glyph_h do
			local source = glyph[row]
			for col = 1, #source do
				if source:sub(col, col) == "#" then
					for dy = 0, scale - 1 do
						for dx = 0, scale - 1 do
							cells[(row - 1) * scale + 1 + dy][origin + (col - 1) * scale + dx] = "face"
						end
					end
				end
			end
		end
		origin = origin + glyph_w * scale + gap
	end

	local lines = {}
	for row = 1, rows do
		local spans = {}
		local function push(text, hl)
			if text == "" then
				return
			end
			local last = spans[#spans]
			if last and last.hl == hl then
				last.text = last.text .. text
				return
			end
			spans[#spans + 1] = { text = text, hl = hl }
		end
		local run = ""
		local run_hl
		local function flush()
			push(run, run_hl)
			run = ""
			run_hl = nil
		end
		for col = 1, cols do
			local kind = cells[row][col]
			local hl = kind == "face" and "ThiranDashMark" or (kind == "shade" and "ThiranDashShade" or nil)
			local text = kind and "█" or " "
			if hl ~= run_hl and run ~= "" then
				flush()
			end
			run = run .. text
			run_hl = hl
		end
		flush()
		while spans[#spans] and spans[#spans].hl == nil do
			table.remove(spans)
		end
		lines[#lines + 1] = { spans = spans, width = span_width(spans) }
	end
	return lines
end

local function branch_name()
	local cwd = vim.fn.getcwd()
	if branch_cache.cwd ~= cwd then
		local result = vim.fn.system({ "git", "-C", cwd, "rev-parse", "--abbrev-ref", "HEAD" })
		local name
		if vim.v.shell_error == 0 then
			name = vim.trim(result)
			if name == "" or name == "HEAD" then
				name = nil
			end
		end
		branch_cache.cwd = cwd
		branch_cache.value = name
	end
	return branch_cache.value
end

local function facts_line(width)
	local version = vim.version()
	local parts = { "Neovim " .. version.major .. "." .. version.minor .. "." .. version.patch }
	local ok, stats = pcall(function()
		return require("lazy").stats()
	end)
	if ok and type(stats) == "table" and type(stats.count) == "number" and stats.count > 0 then
		local loaded = type(stats.loaded) == "number" and stats.loaded or stats.count
		parts[#parts + 1] = loaded .. " of " .. stats.count .. " plugins"
		if type(stats.startuptime) == "number" and stats.startuptime > 0 then
			parts[#parts + 1] = math.floor(stats.startuptime + 0.5) .. " ms"
		end
	end
	local folder = vim.fn.fnamemodify(vim.fn.getcwd(), ":~")
	if display_width(folder) > 28 then
		folder = vim.fn.fnamemodify(vim.fn.getcwd(), ":t")
	end
	parts[#parts + 1] = folder
	local branch = branch_name()
	if branch then
		parts[#parts + 1] = branch
	end

	local function join(list)
		return table.concat(list, "   ·   ")
	end
	local line = join(parts)
	while #parts > 1 and display_width(line) > width - 4 do
		table.remove(parts)
		line = join(parts)
	end
	return line
end

local function restore_status()
	if vim.g.thiran_dash_laststatus == nil then
		return
	end
	vim.o.laststatus = vim.g.thiran_dash_laststatus
	vim.g.thiran_dash_laststatus = nil
end

local function hide_status()
	if vim.g.thiran_dash_laststatus ~= nil then
		return
	end
	if #vim.api.nvim_tabpage_list_wins(0) ~= 1 then
		return
	end
	vim.g.thiran_dash_laststatus = vim.o.laststatus
	vim.o.laststatus = 0
end

local function run(action)
	restore_status()
	action.run()
end

function M.draw(buf, win)
	if not buf or not vim.api.nvim_buf_is_valid(buf) then
		return
	end
	win = win or vim.fn.bufwinid(buf)
	if win == -1 or not vim.api.nvim_win_is_valid(win) then
		return
	end
	paint()

	local width = vim.api.nvim_win_get_width(win)
	local height = vim.api.nvim_win_get_height(win)
	if width < 20 or height < 8 then
		return
	end

	local state = vim.b[buf].thiran_dash or { index = 1 }
	if state.index < 1 or state.index > #ACTIONS then
		state.index = 1
	end

	local block = wordmark()
	local above = height >= 36 and 6 or 3
	local below = height >= 36 and 7 or 3
	for _ = 1, above do
		block[#block + 1] = { text = "" }
	end

	local menu_at = {}
	local icon_w = 2
	local label_w = 0
	for _, action in ipairs(ACTIONS) do
		icon_w = math.max(icon_w, display_width(action.icon))
		label_w = math.max(label_w, display_width(action.label))
	end
	local row_width = 0
	local menu_rows = {}
	local side = "    "
	local after_icon = "      "
	local before_key = "        "
	for i, action in ipairs(ACTIONS) do
		local icon_pad = string.rep(" ", icon_w - display_width(action.icon))
		local label_pad = string.rep(" ", label_w - display_width(action.label))
		local key = "[" .. action.key .. "]"
		local text = side .. action.icon .. icon_pad .. after_icon .. action.label .. label_pad .. before_key .. key .. side
		row_width = math.max(row_width, display_width(text))
		local label_at = #side + #action.icon + #icon_pad + #after_icon
		menu_rows[i] = {
			text = text,
			icon_at = #side,
			icon_bytes = #action.icon,
			label_at = label_at,
			label_bytes = #action.label,
			key_at = label_at + #action.label + #label_pad + #before_key,
			key_bytes = #key,
		}
	end
	local menu_left = math.max(0, math.floor((width - row_width) / 2))

	for i, row in ipairs(menu_rows) do
		block[#block + 1] = {
			text = row.text,
			menu = i,
			icon_at = row.icon_at,
			icon_bytes = row.icon_bytes,
			label_at = row.label_at,
			label_bytes = row.label_bytes,
			key_at = row.key_at,
			key_bytes = row.key_bytes,
		}
		menu_at[i] = #block
	end
	local facts = facts_line(width)
	if facts ~= "" then
		for _ = 1, below do
			block[#block + 1] = { text = "" }
		end
		block[#block + 1] = { text = facts, hl = "ThiranDashMeta" }
	end

	local credit = "developed by Harsith Priyan S"
	local top = math.floor((height - #block) * (height >= 36 and 0.46 or 0.36))
	if top < 1 then
		top = 1
	end
	if top + #block >= height then
		top = math.max(1, height - #block - 1)
	end

	local header_w = 0
	for _, item in ipairs(block) do
		if item.spans then
			header_w = math.max(header_w, item.width or 0)
		end
	end
	local header_left = math.max(0, math.floor((width - header_w) / 2))

	local lines = {}
	for _ = 1, height do
		lines[#lines + 1] = ""
	end
	local marks = {}
	for i, item in ipairs(block) do
		local line_no = top + i - 1
		if line_no >= 1 and line_no < height then
			local text = item.text or ""
			local left
			if item.menu then
				left = menu_left
			elseif item.spans then
				left = header_left
				text = ""
				for _, span in ipairs(item.spans) do
					text = text .. span.text
				end
			else
				left = math.max(0, math.floor((width - display_width(text)) / 2))
			end
			lines[line_no] = string.rep(" ", left) .. text
			marks[#marks + 1] = {
				line = line_no - 1,
				left = left,
				text = text,
				spans = item.spans,
				hl = item.hl,
				menu = item.menu,
				icon_at = item.icon_at,
				icon_bytes = item.icon_bytes,
				label_at = item.label_at,
				label_bytes = item.label_bytes,
				key_at = item.key_at,
				key_bytes = item.key_bytes,
			}
		end
	end
	local credit_left = math.max(0, math.floor((width - vim.fn.strdisplaywidth(credit)) / 2))
	lines[height] = string.rep(" ", credit_left) .. credit

	vim.bo[buf].modifiable = true
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	local ns = vim.api.nvim_create_namespace("thiran_dashboard")
	vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
	local key_col
	local key_line
	for _, mark in ipairs(marks) do
		if mark.menu then
			local selected = mark.menu == state.index
			if selected then
				vim.api.nvim_buf_set_extmark(buf, ns, mark.line, mark.left, {
					end_col = mark.left + #mark.text,
					hl_group = "ThiranDashOn",
				})
				key_line = mark.line + 1
				key_col = mark.left
			end
			vim.api.nvim_buf_set_extmark(buf, ns, mark.line, mark.left + mark.icon_at, {
				end_col = mark.left + mark.icon_at + mark.icon_bytes,
				hl_group = selected and "ThiranDashIconOn" or "ThiranDashIcon",
				priority = 200,
			})
			vim.api.nvim_buf_set_extmark(buf, ns, mark.line, mark.left + mark.label_at, {
				end_col = mark.left + mark.label_at + mark.label_bytes,
				hl_group = selected and "ThiranDashLabelOn" or "ThiranDashLabel",
				priority = 200,
			})
			vim.api.nvim_buf_set_extmark(buf, ns, mark.line, mark.left + mark.key_at, {
				end_col = mark.left + mark.key_at + mark.key_bytes,
				hl_group = selected and "ThiranDashKeyOn" or "ThiranDashKey",
				priority = 200,
			})
		elseif mark.spans then
			local col = mark.left
			for _, span in ipairs(mark.spans) do
				if span.hl and span.text ~= "" then
					vim.api.nvim_buf_set_extmark(buf, ns, mark.line, col, {
						end_col = col + #span.text,
						hl_group = span.hl,
					})
				end
				col = col + #span.text
			end
		elseif mark.hl and mark.text ~= "" then
			vim.api.nvim_buf_set_extmark(buf, ns, mark.line, mark.left, {
				end_col = mark.left + #mark.text,
				hl_group = mark.hl,
			})
		end
	end
	vim.api.nvim_buf_set_extmark(buf, ns, height - 1, credit_left, {
		end_col = credit_left + #credit,
		hl_group = "ThiranDashCredit",
	})
	vim.bo[buf].modifiable = false

	local menu_lines = {}
	for i, at in ipairs(menu_at) do
		menu_lines[i] = top + at - 1
	end
	vim.b[buf].thiran_dash = { index = state.index, lines = menu_lines }
	if key_line then
		pcall(vim.api.nvim_win_set_cursor, win, { key_line, key_col })
	end
end

local function current_action(buf)
	local state = vim.b[buf].thiran_dash
	if not state then
		return ACTIONS[1]
	end
	return ACTIONS[state.index] or ACTIONS[1]
end

local function move(buf, delta)
	local state = vim.b[buf].thiran_dash or { index = 1 }
	local index = state.index + delta
	if index < 1 then
		index = #ACTIONS
	elseif index > #ACTIONS then
		index = 1
	end
	vim.b[buf].thiran_dash = { index = index, lines = state.lines }
	M.draw(buf)
end

local function bind(buf)
	local function map(lhs, rhs)
		vim.keymap.set("n", lhs, rhs, { buffer = buf, nowait = true, silent = true })
	end
	map("j", function()
		move(buf, 1)
	end)
	map("k", function()
		move(buf, -1)
	end)
	map("<Down>", function()
		move(buf, 1)
	end)
	map("<Up>", function()
		move(buf, -1)
	end)
	map("<CR>", function()
		local action = current_action(buf)
		if action then
			run(action)
		end
	end)
	for _, action in ipairs(ACTIONS) do
		map(action.key, function()
			run(action)
		end)
	end
end

local function adopt(buf)
	vim.bo[buf].buftype = "nofile"
	vim.bo[buf].bufhidden = "wipe"
	vim.bo[buf].swapfile = false
	vim.bo[buf].buflisted = false
	vim.bo[buf].filetype = "thiran-dashboard"
	vim.bo[buf].modifiable = true
	local win = vim.fn.bufwinid(buf)
	if win ~= -1 then
		vim.wo[win].number = false
		vim.wo[win].relativenumber = false
		vim.wo[win].signcolumn = "no"
		vim.wo[win].foldenable = false
		vim.wo[win].list = false
		vim.wo[win].spell = false
		vim.wo[win].cursorline = false
		vim.wo[win].winhighlight = "Cursor:ThiranDashCursor"
		vim.wo[win].colorcolumn = ""
		vim.wo[win].statuscolumn = ""
	end
	bind(buf)
	hide_status()
	vim.api.nvim_create_autocmd({ "BufWinLeave", "BufWipeout" }, {
		buffer = buf,
		once = true,
		callback = restore_status,
	})
	M.draw(buf, win ~= -1 and win or nil)
end

function M.open(opts)
	opts = opts or {}
	local buf = vim.api.nvim_get_current_buf()
	local empty = vim.api.nvim_buf_get_name(buf) == "" and vim.bo[buf].buftype == "" and not vim.bo[buf].modified
	if vim.bo[buf].filetype == "thiran-dashboard" then
		M.draw(buf)
		return
	end
	if not empty and not opts.adopt then
		if vim.bo[buf].modified then
			vim.notify("Save this file first.", vim.log.levels.INFO)
			return
		end
		vim.cmd("enew")
		buf = vim.api.nvim_get_current_buf()
	end
	adopt(buf)
end

local function redraw_open()
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		local buf = vim.api.nvim_win_get_buf(win)
		if vim.bo[buf].filetype == "thiran-dashboard" then
			M.draw(buf, win)
		end
	end
end

function M.install()
	vim.api.nvim_create_user_command("ThiranHome", function()
		M.open()
	end, { desc = "Open the Thiran home screen" })

	local group = vim.api.nvim_create_augroup("thiran_dashboard", { clear = true })
	vim.api.nvim_create_autocmd("StdinReadPost", {
		group = group,
		callback = function()
			vim.g.thiran_dash_skip = true
		end,
	})
	vim.api.nvim_create_autocmd("VimEnter", {
		group = group,
		callback = function()
			if vim.g.thiran_dash_skip or vim.fn.argc(-1) > 0 then
				return
			end
			vim.schedule(function()
				local buf = vim.api.nvim_get_current_buf()
				if vim.api.nvim_buf_get_name(buf) ~= "" or vim.bo[buf].buftype ~= "" then
					return
				end
				M.open({ adopt = true })
			end)
		end,
	})
	vim.api.nvim_create_autocmd("VimResized", {
		group = group,
		callback = redraw_open,
	})
	vim.api.nvim_create_autocmd("ColorScheme", {
		group = group,
		callback = redraw_open,
	})
	vim.api.nvim_create_autocmd("User", {
		group = group,
		pattern = "VeryLazy",
		callback = redraw_open,
	})
end

return M
