-- The first window a new install sees.
--
-- It asks who answers in chat, then notes, notebooks, and the frame.
-- :ThiranSetup opens it again. The first launch opens it on its own.
-- :ThiranSetup test walks these screens and does not save or sign in.

local setup = require("thiran.config.setup")

local WIDTH = 66
local AGENTS = {
	{ id = "cursor", label = "Cursor" },
	{ id = "claude", label = "Claude" },
	{ id = "gemini", label = "Gemini" },
	{ id = "openai", label = "GPT" },
}
local NAME = {
	cursor = "Cursor",
	claude = "Claude",
	gemini = "Gemini",
	openai = "GPT",
}
local SIGN = { "With love, Harsith Priyan S ❤", "ThiranWelcomeMuted" }

local S = {
	buf = nil,
	win = nil,
	draft = nil,
	history = {},
	spec = nil,
	index = 1,
	field_line = nil,
	dry = false,
}

local go, refresh, close, commit

local function paint_highlights()
	local ok, p = pcall(require, "thiran.theme.palette")
	local function hi(name, value)
		vim.api.nvim_set_hl(0, name, value)
	end
	if not ok then
		hi("ThiranWelcomeNormal", { link = "NormalFloat" })
		hi("ThiranWelcomeBorder", { link = "FloatBorder" })
		hi("ThiranWelcomeTitle", { link = "Title" })
		hi("ThiranWelcomeAccent", { link = "Title" })
		hi("ThiranWelcomeMuted", { link = "Comment" })
		hi("ThiranWelcomeText", { link = "NormalFloat" })
		hi("ThiranWelcomeSelect", { link = "Visual" })
		return
	end
	hi("ThiranWelcomeNormal", { fg = p.text, bg = p.float })
	hi("ThiranWelcomeBorder", { fg = p.border_strong, bg = p.float })
	hi("ThiranWelcomeTitle", { fg = p.ink, bg = p.accent, bold = true })
	hi("ThiranWelcomeAccent", { fg = p.accent, bg = p.float, bold = true })
	hi("ThiranWelcomeMuted", { fg = p.muted, bg = p.float })
	hi("ThiranWelcomeText", { fg = p.text, bg = p.float })
	hi("ThiranWelcomeSelect", { fg = p.bright, bg = p.hover })
end

local function pad(text)
	if #text >= WIDTH then
		return text
	end
	return text .. string.rep(" ", WIDTH - #text)
end

local function agent_list(set)
	local out = {}
	for _, agent in ipairs(AGENTS) do
		if set[agent.id] then
			out[#out + 1] = agent.id
		end
	end
	return out
end

local function agent_bin()
	local on_path = vim.fn.exepath("agent")
	if on_path ~= "" then
		return on_path
	end
	local fallback = vim.fs.normalize("~/.local/bin/agent")
	if vim.fn.executable(fallback) == 1 then
		return fallback
	end
end

local function existing_vault()
	local ok, vault = pcall(require, "thiran.config.vault")
	if not ok or type(vault) ~= "table" or type(vault.workspaces) ~= "table" then
		return ""
	end
	local first = vault.workspaces[1]
	if type(first) ~= "table" or type(first.path) ~= "string" then
		return ""
	end
	if first.path == "~/path/to/your/vault" then
		return ""
	end
	return first.path
end

local function new_draft()
	local saved = setup.get()
	local draft = {
		agent_set = {},
		default_agent = "cursor",
		notes = true,
		vault = existing_vault(),
		notebooks = true,
		border = "single",
		login_i = 1,
		gemini_mode = "choose",
		started = {},
		login_done = {},
	}
	if type(saved) ~= "table" then
		return draft
	end
	if type(saved.agents) == "table" then
		for _, id in ipairs(saved.agents) do
			draft.agent_set[id] = true
		end
	end
	if type(saved.default_agent) == "string" and saved.default_agent ~= "" then
		draft.default_agent = saved.default_agent
	end
	if type(saved.notes) == "boolean" then
		draft.notes = saved.notes
	end
	if type(saved.vault) == "string" and saved.vault ~= "" then
		draft.vault = saved.vault
	end
	if type(saved.notebooks) == "boolean" then
		draft.notebooks = saved.notebooks
	end
	if saved.border == "single" or saved.border == "rounded" then
		draft.border = saved.border
	end
	return draft
end

local function body_line(entry)
	if type(entry) == "string" then
		return entry, "ThiranWelcomeText"
	end
	return entry[1], entry[2] or "ThiranWelcomeText"
end

local function build(spec)
	local lines = { pad("") }
	local groups = { "ThiranWelcomeNormal" }
	for _, entry in ipairs(spec.body or {}) do
		local text, group = body_line(entry)
		lines[#lines + 1] = pad("  " .. text)
		groups[#groups + 1] = group
	end
	lines[#lines + 1] = pad("")
	groups[#groups + 1] = "ThiranWelcomeNormal"
	local first
	for i, choice in ipairs(spec.choices or {}) do
		if not first then
			first = #lines + 1
		end
		local mark = "  "
		if choice.toggle then
			mark = choice.on and "  [x]  " or "  [ ]  "
		else
			mark = "       "
		end
		lines[#lines + 1] = pad(mark .. choice.label)
		groups[#groups + 1] = i == S.index and "ThiranWelcomeSelect" or "ThiranWelcomeText"
	end
	local field_line
	if spec.field ~= nil then
		lines[#lines + 1] = pad("")
		groups[#groups + 1] = "ThiranWelcomeNormal"
		field_line = #lines + 1
		lines[#lines + 1] = "  " .. spec.field
		groups[#groups + 1] = "ThiranWelcomeSelect"
	end
	lines[#lines + 1] = pad("")
	groups[#groups + 1] = "ThiranWelcomeNormal"
	return lines, groups, field_line, first
end

local function title_chip()
	if S.dry then
		return " thiran  test "
	end
	return " thiran "
end

local function place(height)
	local ui = vim.api.nvim_list_uis()[1]
	if not ui or not S.win or not vim.api.nvim_win_is_valid(S.win) then
		return
	end
	local row = math.max(0, math.floor((ui.height - height) / 2) - 1)
	local col = math.max(0, math.floor((ui.width - WIDTH) / 2))
	local border = "single"
	local ok, theme = pcall(require, "thiran.config.theme")
	if ok and (theme.border == "single" or theme.border == "rounded") then
		border = theme.border
	end
	vim.api.nvim_win_set_config(S.win, {
		relative = "editor",
		width = WIDTH,
		height = height,
		row = row,
		col = col,
		border = border,
		title = { { title_chip(), "ThiranWelcomeTitle" } },
		title_pos = "center",
		footer = { { " " .. (S.spec.footer or "") .. " ", "ThiranWelcomeMuted" } },
		footer_pos = "center",
		zindex = 200,
	})
end

local steps
local steps_for

local function field_value()
	if not S.field_line or not S.buf or not vim.api.nvim_buf_is_valid(S.buf) then
		return ""
	end
	local line = vim.api.nvim_buf_get_lines(S.buf, S.field_line - 1, S.field_line, false)[1] or ""
	return vim.trim(line)
end

local function paint_lines(preserve_field)
	if not S.buf or not vim.api.nvim_buf_is_valid(S.buf) or not S.spec then
		return
	end
	if preserve_field and S.spec.field ~= nil and S.field_line then
		S.spec.field = field_value()
	end
	local lines, groups, field_line, first = build(S.spec)
	S.field_line = field_line
	vim.bo[S.buf].modifiable = true
	vim.api.nvim_buf_set_lines(S.buf, 0, -1, false, lines)
	local ns = vim.api.nvim_create_namespace("thiran_welcome")
	vim.api.nvim_buf_clear_namespace(S.buf, ns, 0, -1)
	for i, group in ipairs(groups) do
		vim.api.nvim_buf_set_extmark(S.buf, ns, i - 1, 0, { line_hl_group = group })
	end
	if S.spec.field == nil then
		vim.bo[S.buf].modifiable = false
	end
	place(#lines)
	if not S.win or not vim.api.nvim_win_is_valid(S.win) then
		return
	end
	if field_line then
		local col = math.min(2 + #(S.spec.field or ""), WIDTH - 1)
		vim.api.nvim_win_set_cursor(S.win, { field_line, col })
	elseif first then
		vim.api.nvim_win_set_cursor(S.win, { first + S.index - 1, 2 })
	end
end

local function show(id)
	S.field_line = nil
	S.spec = steps_for(id)
	S.index = S.spec.index or 1
	paint_lines(false)
	if S.spec.field ~= nil and S.win and vim.api.nvim_win_is_valid(S.win) then
		vim.api.nvim_set_current_win(S.win)
		vim.cmd("startinsert")
	elseif vim.fn.mode() == "i" then
		vim.cmd("stopinsert")
	end
	if S.spec.start then
		S.spec.start()
	end
end

steps_for = function(id)
	local spec = steps[id](S.draft)
	spec.id = id
	return spec
end

local function advance_login()
	local draft = S.draft
	draft.login_i = draft.login_i + 1
	draft.gemini_mode = "choose"
	if draft.login_i > #agent_list(draft.agent_set) then
		go("notes")
		return
	end
	refresh()
end

local function finish_login(agent)
	if S.history[#S.history] ~= "login" then
		return
	end
	if S.draft.login_done[agent] then
		return
	end
	S.draft.login_done[agent] = true
	advance_login()
end

go = function(id)
	S.history[#S.history + 1] = id
	show(id)
end

refresh = function()
	show(S.history[#S.history])
end

close = function()
	if vim.fn.mode() == "i" then
		vim.cmd("stopinsert")
	end
	if S.win and vim.api.nvim_win_is_valid(S.win) then
		vim.api.nvim_win_close(S.win, true)
	end
	S.win = nil
	if S.buf and vim.api.nvim_buf_is_valid(S.buf) then
		vim.api.nvim_buf_delete(S.buf, { force = true })
	end
	S.buf = nil
	pcall(vim.api.nvim_del_augroup_by_name, "thiran_welcome")
end

commit = function(draft)
	if S.dry then
		return
	end
	local agents = agent_list(draft.agent_set)
	local default_agent = draft.default_agent
	if not vim.tbl_contains(agents, default_agent) then
		default_agent = agents[1] or "cursor"
	end
	setup.save({
		completed = true,
		agents = agents,
		default_agent = default_agent,
		notes = draft.notes and true or false,
		vault = draft.vault or "",
		notebooks = draft.notebooks and true or false,
		border = draft.border == "rounded" and "rounded" or "single",
	})
end

local function keep_defaults()
	if S.dry then
		close()
		vim.notify("Test closed. Nothing was changed.", vim.log.levels.INFO)
		return
	end
	commit({
		agent_set = { cursor = true },
		default_agent = "cursor",
		notes = true,
		vault = "",
		notebooks = true,
		border = "single",
	})
	close()
	vim.notify("Defaults kept. :ThiranSetup opens the choices again.", vim.log.levels.INFO)
end

local function back()
	if #S.history <= 1 then
		return
	end
	S.history[#S.history] = nil
	S.draft.login_i = 1
	S.draft.gemini_mode = "choose"
	S.draft.started = {}
	S.draft.login_done = {}
	show(S.history[#S.history])
end

local function on_enter()
	local spec = S.spec
	if not spec then
		return
	end
	if spec.field ~= nil then
		if vim.fn.mode() == "i" then
			vim.cmd("stopinsert")
		end
		spec.on_submit(field_value())
		return
	end
	local choice = spec.choices and spec.choices[S.index]
	if choice and spec.on_enter then
		spec.on_enter(choice)
	end
end

local function on_space()
	local choice = S.spec and S.spec.choices and S.spec.choices[S.index]
	if not choice or not choice.toggle then
		return
	end
	choice.on = not choice.on
	S.draft.agent_set[choice.id] = choice.on or nil
	paint_lines()
end

local function move(delta)
	if not S.spec or not S.spec.choices or #S.spec.choices == 0 then
		return
	end
	S.index = S.index + delta
	if S.index < 1 then
		S.index = #S.spec.choices
	elseif S.index > #S.spec.choices then
		S.index = 1
	end
	paint_lines()
end

local function open_cursor_login()
	if S.dry then
		return
	end
	local draft = S.draft
	if draft.started.cursor then
		return
	end
	draft.started.cursor = true
	local cmd = agent_bin()
	if not cmd then
		return
	end
	vim.cmd("botright 14split")
	vim.cmd("terminal " .. vim.fn.shellescape(cmd) .. " login")
	local term = vim.api.nvim_get_current_buf()
	vim.api.nvim_create_autocmd("TermClose", {
		buffer = term,
		once = true,
		callback = function()
			vim.schedule(function()
				if vim.api.nvim_buf_is_valid(term) then
					pcall(vim.api.nvim_buf_delete, term, { force = true })
				end
				if S.draft == draft then
					finish_login("cursor")
				end
			end)
		end,
	})
end

local function open_browser_login(agent, command)
	if S.dry then
		return
	end
	local draft = S.draft
	if draft.started[agent] then
		return
	end
	draft.started[agent] = true
	vim.schedule(function()
		local ok, err = pcall(function()
			require("lazy").load({ plugins = { "avante.nvim" } })
			vim.cmd(command)
		end)
		if not ok then
			vim.notify(NAME[agent] .. " sign-in did not start.\n" .. tostring(err), vim.log.levels.WARN)
		end
	end)
end

steps = {
	welcome = function()
		local body
		local footer
		if S.dry then
			footer = "enter continues    q closes"
			body = {
				{ "Test.", "ThiranWelcomeAccent" },
				"",
				"The same screens. Nothing here is saved, and no sign-in starts.",
				{ "Close this whenever you want. The install is left as it was.", "ThiranWelcomeMuted" },
				"",
				SIGN,
			}
		else
			footer = "enter continues    q keeps the defaults"
			body = {
				{ "Welcome.", "ThiranWelcomeAccent" },
				"",
				"Pick who answers in chat, then notes and notebooks.",
				"This window opens on its own once.",
				{ ":ThiranSetup brings it back.", "ThiranWelcomeMuted" },
				"",
				SIGN,
			}
		end
		return {
			footer = footer,
			index = 1,
			body = body,
			choices = {
				{ id = "setup", label = "Set this up" },
				{ id = "defaults", label = "Keep the defaults" },
			},
			on_enter = function(choice)
				if choice.id == "defaults" then
					keep_defaults()
					return
				end
				go("agents")
			end,
		}
	end,

	agents = function(draft)
		local choices = {}
		for _, agent in ipairs(AGENTS) do
			choices[#choices + 1] = {
				id = agent.id,
				label = agent.label,
				toggle = true,
				on = draft.agent_set[agent.id] and true or false,
			}
		end
		choices[#choices + 1] = { id = "none", label = "Continue with none" }
		return {
			footer = "space toggles    enter continues    b back",
			index = 1,
			body = {
				{ "Who answers in chat?", "ThiranWelcomeAccent" },
				"",
				"More than one is fine. Each login stays separate.",
				{ "Continue with none leaves sign-in for later.", "ThiranWelcomeMuted" },
			},
			choices = choices,
			on_enter = function(choice)
				if choice.id == "none" then
					draft.agent_set = {}
				end
				local picked = agent_list(draft.agent_set)
				if #picked == 0 then
					draft.default_agent = "cursor"
					go("notes")
				elseif #picked == 1 then
					draft.default_agent = picked[1]
					draft.login_i = 1
					go("signin")
				else
					if not draft.agent_set[draft.default_agent] then
						draft.default_agent = picked[1]
					end
					go("default")
				end
			end,
		}
	end,

	default = function(draft)
		local choices = {}
		local index = 1
		for _, id in ipairs(agent_list(draft.agent_set)) do
			choices[#choices + 1] = { id = id, label = NAME[id] }
			if id == draft.default_agent then
				index = #choices
			end
		end
		return {
			footer = "enter continues    b back",
			index = index,
			body = {
				{ "Which one should chat open with?", "ThiranWelcomeAccent" },
				"",
				"The others stay signed in beside it.",
			},
			choices = choices,
			on_enter = function(choice)
				draft.default_agent = choice.id
				draft.login_i = 1
				go("signin")
			end,
		}
	end,

	signin = function()
		return {
			footer = "enter continues    b back",
			index = 1,
			body = {
				{ "Sign in now?", "ThiranWelcomeAccent" },
				"",
				"You can also do this later with Space a o.",
			},
			choices = {
				{ id = "now", label = "Sign in now" },
				{ id = "later", label = "Later" },
			},
			on_enter = function(choice)
				S.draft.login_i = 1
				S.draft.gemini_mode = "choose"
				if choice.id == "now" then
					go("login")
					return
				end
				go("notes")
			end,
		}
	end,

	login = function(draft)
		local picked = agent_list(draft.agent_set)
		local agent = picked[draft.login_i]
		if agent == "gemini" and draft.gemini_mode ~= "key" then
			local note = "The key stays on this machine, outside the repository."
			if S.dry then
				note = "Test only. A key typed next is not stored."
			end
			return {
				footer = "enter continues    b back",
				index = 1,
				body = {
					{ "Gemini", "ThiranWelcomeAccent" },
					"",
					"An API key, or the gemini CLI later.",
					{ note, "ThiranWelcomeMuted" },
				},
				choices = {
					{ id = "key", label = "Enter an API key" },
					{ id = "cli", label = "Use the CLI later" },
				},
				on_enter = function(choice)
					if choice.id == "cli" then
						finish_login("gemini")
						return
					end
					draft.gemini_mode = "key"
					refresh()
				end,
			}
		end
		if agent == "gemini" then
			local footer = "enter saves the key    esc back"
			local hint = "Empty continues without saving one."
			if S.dry then
				footer = "enter continues    esc back"
				hint = "Test only. Enter does not store this."
			end
			return {
				footer = footer,
				field = "",
				body = {
					{ "Gemini API key", "ThiranWelcomeAccent" },
					"",
					"Paste the key, then press enter.",
					{ hint, "ThiranWelcomeMuted" },
				},
				on_submit = function(value)
					if value ~= "" and not S.dry then
						setup.write_gemini_key(value)
					end
					finish_login("gemini")
				end,
			}
		end
		local detail
		local start
		if S.dry then
			detail = "Test only. Nothing signs in. Enter continues."
		elseif agent == "cursor" then
			if agent_bin() then
				detail = "Finish in the terminal below. This continues when that login exits."
				start = open_cursor_login
			else
				detail = "The Cursor CLI is not installed. Install it, then run agent login."
			end
		elseif agent == "claude" then
			detail = "The browser opens for Claude. Press enter here when that finishes."
			start = function()
				open_browser_login("claude", "Avante claude login")
			end
		else
			detail = "The browser opens for ChatGPT. Press enter here when that finishes."
			start = function()
				open_browser_login("openai", "Avante chatgpt login")
			end
		end
		return {
			footer = "enter continues    b back",
			index = 1,
			body = {
				{ NAME[agent], "ThiranWelcomeAccent" },
				"",
				detail,
			},
			choices = {
				{ id = "next", label = "Continue" },
			},
			start = start,
			on_enter = function()
				finish_login(agent)
			end,
		}
	end,

	notes = function(draft)
		return {
			footer = "enter continues    b back",
			index = draft.notes and 1 or 2,
			body = {
				{ "Notes", "ThiranWelcomeAccent" },
				"",
				"Obsidian and the markdown view, for a vault of notes.",
			},
			choices = {
				{ id = true, label = "On" },
				{ id = false, label = "Off" },
			},
			on_enter = function(choice)
				draft.notes = choice.id
				if choice.id then
					go("vault")
					return
				end
				go("notebooks")
			end,
		}
	end,

	vault = function(draft)
		return {
			footer = "enter saves the folder    esc back",
			field = draft.vault or "",
			body = {
				{ "Vault folder", "ThiranWelcomeAccent" },
				"",
				"The folder that contains .obsidian.",
				{ "Leave this empty to decide later.", "ThiranWelcomeMuted" },
			},
			on_submit = function(value)
				draft.vault = value
				go("notebooks")
			end,
		}
	end,

	notebooks = function(draft)
		return {
			footer = "enter continues    b back",
			index = draft.notebooks and 1 or 2,
			body = {
				{ "Notebooks", "ThiranWelcomeAccent" },
				"",
				"Jupyter cells in Neovim. This adds a small Python host.",
			},
			choices = {
				{ id = true, label = "On" },
				{ id = false, label = "Off" },
			},
			on_enter = function(choice)
				draft.notebooks = choice.id
				go("frames")
			end,
		}
	end,

	frames = function(draft)
		return {
			footer = "enter finishes    b back",
			index = draft.border == "rounded" and 2 or 1,
			body = {
				{ "Frames", "ThiranWelcomeAccent" },
				"",
				"The border on floats, the file tree, and chat.",
			},
			choices = {
				{ id = "single", label = "Square" },
				{ id = "rounded", label = "Rounded" },
			},
			on_enter = function(choice)
				draft.border = choice.id
				go("done")
			end,
		}
	end,

	done = function(draft)
		local picked = agent_list(draft.agent_set)
		if not vim.tbl_contains(picked, draft.default_agent) then
			draft.default_agent = picked[1] or "cursor"
		end
		local names = {}
		for _, id in ipairs(picked) do
			names[#names + 1] = NAME[id]
		end
		local chat = #names > 0 and table.concat(names, ", ") or "later"
		local opens = #names > 0 and (NAME[draft.default_agent] or draft.default_agent) or "Space a o, when you want it"
		local closing = "Restart Neovim so notes, notebooks, and frames follow this."
		if S.dry then
			closing = "Test only. Nothing was saved."
		else
			commit(draft)
		end
		return {
			footer = "enter closes",
			index = 1,
			body = {
				{ S.dry and "Test finished." or "Ready.", "ThiranWelcomeAccent" },
				"",
				"Chat        " .. chat,
				"Opens with  " .. opens,
				"Notes       " .. (draft.notes and "on" or "off"),
				"Vault       " .. ((draft.notes and draft.vault ~= "") and draft.vault or "later"),
				"Notebooks   " .. (draft.notebooks and "on" or "off"),
				"Frames      " .. (draft.border == "rounded" and "rounded" or "square"),
				"",
				{ closing, "ThiranWelcomeMuted" },
				"",
				SIGN,
			},
			choices = {
				{ id = "close", label = "Close" },
			},
			on_enter = function()
				local dry = S.dry
				close()
				if dry then
					vim.notify("Test finished. Nothing was changed.", vim.log.levels.INFO)
				end
			end,
		}
	end,
}

local function map_keys(buf)
	local function map(mode, lhs, rhs)
		vim.keymap.set(mode, lhs, rhs, { buffer = buf, nowait = true, silent = true })
	end
	map("n", "j", function()
		move(1)
	end)
	map("n", "k", function()
		move(-1)
	end)
	map("n", "<Down>", function()
		move(1)
	end)
	map("n", "<Up>", function()
		move(-1)
	end)
	map("n", "<Space>", on_space)
	map("n", "<CR>", on_enter)
	map("i", "<CR>", on_enter)
	map("n", "b", back)
	map("n", "<BS>", back)
	map("n", "q", function()
		if S.spec and S.spec.id == "welcome" then
			keep_defaults()
			return
		end
		if S.spec and S.spec.id == "done" then
			close()
			return
		end
		back()
	end)
	local function leave()
		if S.spec and S.spec.id == "login" and S.draft.gemini_mode == "key" then
			S.draft.gemini_mode = "choose"
			refresh()
			return
		end
		if S.spec and S.spec.id == "done" then
			close()
			return
		end
		if S.spec and S.spec.id == "welcome" then
			return
		end
		back()
	end
	map("n", "<Esc>", leave)
	map("i", "<Esc>", function()
		if vim.fn.mode() == "i" then
			vim.cmd("stopinsert")
		end
		leave()
	end)
end

local M = {}

function M.open(opts)
	local dry = type(opts) == "table" and opts.dry or false
	if S.win and vim.api.nvim_win_is_valid(S.win) then
		if S.dry == dry then
			vim.api.nvim_set_current_win(S.win)
			return
		end
		close()
	end
	S.dry = dry
	paint_highlights()
	S.draft = new_draft()
	S.history = {}
	S.buf = vim.api.nvim_create_buf(false, true)
	vim.bo[S.buf].filetype = "thiran-welcome"
	vim.bo[S.buf].buftype = "nofile"
	vim.bo[S.buf].bufhidden = "wipe"
	vim.bo[S.buf].swapfile = false
	local ui = vim.api.nvim_list_uis()[1] or { width = 80, height = 24 }
	S.win = vim.api.nvim_open_win(S.buf, true, {
		relative = "editor",
		width = WIDTH,
		height = 12,
		row = math.max(0, math.floor((ui.height - 12) / 2)),
		col = math.max(0, math.floor((ui.width - WIDTH) / 2)),
		style = "minimal",
		border = "single",
		zindex = 200,
		title = { { title_chip(), "ThiranWelcomeTitle" } },
		title_pos = "center",
	})
	vim.wo[S.win].winhighlight =
		"Normal:ThiranWelcomeNormal,FloatBorder:ThiranWelcomeBorder,FloatTitle:ThiranWelcomeTitle,FloatFooter:ThiranWelcomeMuted"
	vim.wo[S.win].wrap = false
	vim.wo[S.win].number = false
	vim.wo[S.win].relativenumber = false
	vim.wo[S.win].signcolumn = "no"
	vim.wo[S.win].statuscolumn = ""
	map_keys(S.buf)
	local group = vim.api.nvim_create_augroup("thiran_welcome", { clear = true })
	vim.api.nvim_create_autocmd("VimResized", {
		group = group,
		callback = function()
			paint_lines(true)
		end,
	})
	go("welcome")
end

return M
