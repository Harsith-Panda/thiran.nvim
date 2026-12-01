-- Daily notes for the vault, and a PDF copy in a folder the user picks.
--
-- The Markdown stays inside the Obsidian vault, so Obsidian sees it.
-- The PDF is the only file written to the other folder, meant for Google Drive.
-- :ThiranSetup stores the folder names. They are not written into this repository.

local M = {}

local function clean_dir(value)
	value = vim.trim(value or ""):gsub("\\", "/")
	if value == "" or value:find("^/") or value:find("^%a:/") or value:find("%.%.") then
		return "daily"
	end
	return (value:gsub("/+$", ""))
end

function M.settings()
	local saved = require("thiran.config.setup").get()
	local notes_on = true
	local daily = true
	local daily_dir = "daily"
	local pdf_dir = ""
	if type(saved) == "table" and saved.completed == true then
		if type(saved.notes) == "boolean" then
			notes_on = saved.notes
		end
		if type(saved.daily) == "boolean" then
			daily = saved.daily
		end
		if type(saved.daily_dir) == "string" then
			daily_dir = clean_dir(saved.daily_dir)
		end
		if type(saved.pdf_dir) == "string" then
			pdf_dir = vim.trim(saved.pdf_dir)
		end
	end
	return {
		notes = notes_on,
		daily = notes_on and daily,
		daily_dir = daily_dir,
		pdf_dir = pdf_dir,
	}
end

local function vault_root()
	local ok, vault = pcall(require, "thiran.config.vault")
	if not ok or type(vault) ~= "table" or type(vault.workspaces) ~= "table" then
		return nil
	end
	local first = vault.workspaces[1]
	if type(first) ~= "table" or type(first.path) ~= "string" or first.path == "" then
		return nil
	end
	if first.path == "~/path/to/your/vault" then
		return nil
	end
	return vim.fs.normalize(vim.fn.expand(first.path))
end

function M.notes_dir()
	local root = vault_root()
	if not root then
		return nil
	end
	return vim.fs.joinpath(root, M.settings().daily_dir)
end

function M.today_path()
	local dir = M.notes_dir()
	if not dir then
		return nil
	end
	return vim.fs.joinpath(dir, os.date("%Y-%m-%d") .. ".md")
end

local function ready()
	local cfg = M.settings()
	if not cfg.notes then
		vim.notify("Notes are off. Turn them on with :ThiranSetup.", vim.log.levels.INFO)
		return false
	end
	if not cfg.daily then
		vim.notify("Daily notes are off. Turn them on with :ThiranSetup.", vim.log.levels.INFO)
		return false
	end
	if not vault_root() then
		vim.notify("Set the vault folder with :ThiranSetup.", vim.log.levels.INFO)
		return false
	end
	return true
end

local function ensure_today()
	local dir = M.notes_dir()
	local path = M.today_path()
	vim.fn.mkdir(dir, "p")
	if vim.fn.filereadable(path) ~= 1 then
		vim.fn.writefile({ "# Notes for " .. os.date("%Y-%m-%d"), "" }, path)
	end
	return path
end

local function clock()
	local hour = tonumber(os.date("%H"))
	local suffix = "AM"
	if hour >= 12 then
		suffix = "PM"
	end
	hour = hour % 12
	if hour == 0 then
		hour = 12
	end
	return string.format("%d:%s %s", hour, os.date("%M"), suffix)
end

local function append_stamp(buf)
	local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
	while lines[#lines] == "" do
		lines[#lines] = nil
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = "## " .. clock()
	lines[#lines + 1] = ""
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	return #lines
end

local function open_float(path)
	local buf = vim.fn.bufadd(path)
	vim.fn.bufload(buf)
	vim.bo[buf].filetype = "markdown"
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		if vim.api.nvim_win_get_buf(win) == buf and vim.api.nvim_win_get_config(win).relative ~= "" then
			vim.api.nvim_set_current_win(win)
			return buf
		end
	end
	local ui = vim.api.nvim_list_uis()[1] or { width = 80, height = 24 }
	local width = math.min(math.max(52, math.floor(ui.width * 0.62)), ui.width - 4)
	local height = math.min(math.max(14, math.floor(ui.height * 0.55)), ui.height - 4)
	local border = "single"
	local ok, theme = pcall(require, "thiran.config.theme")
	if ok and (theme.border == "single" or theme.border == "rounded") then
		border = theme.border
	end
	local prev = vim.api.nvim_get_current_win()
	local win = vim.api.nvim_open_win(buf, true, {
		relative = "editor",
		width = width,
		height = height,
		row = math.max(0, math.floor((ui.height - height) / 2)),
		col = math.max(0, math.floor((ui.width - width) / 2)),
		border = border,
		title = " note ",
		title_pos = "center",
	})
	local function shut()
		if vim.api.nvim_win_is_valid(win) then
			vim.api.nvim_set_current_win(win)
			pcall(vim.cmd, "hide")
		end
		if vim.api.nvim_win_is_valid(prev) then
			vim.api.nvim_set_current_win(prev)
		end
	end
	local opts = { buffer = buf, nowait = true, silent = true }
	vim.keymap.set("n", "q", shut, opts)
	vim.keymap.set({ "n", "i" }, "<M-w>", shut, opts)
	vim.keymap.set({ "n", "i" }, "<M-q>", shut, opts)
	return buf
end

function M.open()
	if not ready() then
		return
	end
	local path = ensure_today()
	local buf
	vim.opt.shortmess:append("A")
	if vim.g.thiran_note_standalone then
		vim.o.swapfile = false
		if not pcall(vim.cmd.edit, path) then
			vim.cmd("silent! edit " .. vim.fn.fnameescape(path))
		end
		buf = vim.api.nvim_get_current_buf()
		local opened = vim.uv.fs_realpath(vim.api.nvim_buf_get_name(buf))
		local wanted = vim.uv.fs_realpath(path)
		if opened == nil or opened ~= wanted then
			vim.notify("Could not open today's note.", vim.log.levels.WARN)
			return
		end
		vim.bo[buf].filetype = "markdown"
		vim.o.laststatus = 0
		vim.o.showtabline = 0
		local function leave()
			vim.cmd("confirm qa")
		end
		local opts = { buffer = buf, nowait = true, silent = true }
		vim.keymap.set("n", "q", leave, opts)
		vim.keymap.set({ "n", "i" }, "<M-w>", leave, opts)
		vim.keymap.set({ "n", "i" }, "<M-q>", leave, opts)
	else
		buf = open_float(path)
	end
	local row = append_stamp(buf)
	vim.api.nvim_win_set_cursor(0, { row, 0 })
	vim.cmd("normal! zz")
	vim.cmd("startinsert")
end

local function mtime(stat)
	if not stat or stat.mtime == nil then
		return 0
	end
	if type(stat.mtime) == "table" then
		return stat.mtime.sec or 0
	end
	return stat.mtime
end

local function pdf_engine()
	if vim.fn.executable("xelatex") == 1 then
		return "xelatex"
	end
	if vim.fn.executable("pdflatex") == 1 then
		return "pdflatex"
	end
	if vim.fn.executable("typst") == 1 then
		return "typst"
	end
end

function M.build(path)
	local cfg = M.settings()
	if not cfg.daily then
		return
	end
	if cfg.pdf_dir == "" then
		if not vim.g.thiran_pdf_warned then
			vim.g.thiran_pdf_warned = true
			vim.notify("No PDF folder yet. Set one with :ThiranSetup.", vim.log.levels.INFO)
		end
		return
	end
	if vim.fn.executable("pandoc") ~= 1 then
		vim.notify("Pandoc is not installed, so the PDF was not written.", vim.log.levels.WARN)
		return
	end
	local engine = pdf_engine()
	if not engine then
		vim.notify("Pandoc needs xelatex, pdflatex, or typst to write a PDF.", vim.log.levels.WARN)
		return
	end
	local dir = vim.fs.normalize(vim.fn.expand(cfg.pdf_dir))
	vim.fn.mkdir(dir, "p")
	local target = vim.fs.joinpath(dir, vim.fn.fnamemodify(path, ":t:r") .. ".pdf")
	local cmd = { "pandoc", path, "--pdf-engine=" .. engine, "-V", "geometry:margin=1in", "-o", target }
	vim.system(cmd, { text = true }, function(result)
		vim.schedule(function()
			if result.code == 0 then
				vim.notify("PDF written.", vim.log.levels.INFO)
				return
			end
			local detail = vim.trim(result.stderr or "")
			if detail == "" then
				detail = "Pandoc could not write the PDF."
			end
			vim.notify(detail, vim.log.levels.WARN)
		end)
	end)
end

function M.open_latest()
	local cfg = M.settings()
	if cfg.pdf_dir == "" then
		vim.notify("Set a PDF folder with :ThiranSetup.", vim.log.levels.INFO)
		return
	end
	local dir = vim.fs.normalize(vim.fn.expand(cfg.pdf_dir))
	local newest
	local newest_time = -1
	local ok, iter = pcall(vim.fs.dir, dir)
	if not ok or iter == nil then
		vim.notify("No PDFs in that folder yet.", vim.log.levels.INFO)
		return
	end
	for name, kind in iter do
		if kind == "file" and name:lower():match("%.pdf$") then
			local path = vim.fs.joinpath(dir, name)
			local when = mtime(vim.uv.fs_stat(path))
			if when > newest_time then
				newest = path
				newest_time = when
			end
		end
	end
	if not newest then
		vim.notify("No PDFs in that folder yet.", vim.log.levels.INFO)
		return
	end
	vim.ui.open(newest)
end

local function in_notes_dir(path)
	local dir = M.notes_dir()
	if not dir or type(path) ~= "string" or path == "" then
		return false
	end
	path = vim.fs.normalize(path)
	dir = vim.fs.normalize(dir)
	if dir:sub(-1) ~= "/" then
		dir = dir .. "/"
	end
	return path:sub(1, #dir) == dir and path:sub(-3) == ".md"
end

local LAUNCHER = [[#!/bin/sh
# thiran-note
# Runs in this terminal. Closing Neovim returns you here.

if ! command -v nvim >/dev/null 2>&1; then
	printf '%s\n' "thiran-note: nvim is not on PATH" >&2
	exit 127
fi
case "${1:-}" in
"" | latest | pdf) ;;
*)
	printf '%s\n' "thiran-note: the only extras are latest and pdf" >&2
	exit 2
	;;
esac

if [ -n "${1:-}" ]; then
	exec nvim --cmd 'set shortmess+=A' --cmd 'lua vim.g.thiran_dash_skip = true' --cmd 'lua vim.g.thiran_skip_setup = true' --cmd 'lua vim.g.thiran_note_standalone = true' "+ThiranNote $1"
fi
exec nvim --cmd 'set shortmess+=A' --cmd 'lua vim.g.thiran_dash_skip = true' --cmd 'lua vim.g.thiran_skip_setup = true' --cmd 'lua vim.g.thiran_note_standalone = true' +ThiranNote
]]

local LAUNCHER_CMD = [[@echo off
rem thiran-note
where nvim >nul 2>&1
if errorlevel 1 (
	echo thiran-note: nvim is not on PATH 1>&2
	exit /b 127
)
if /I "%~1"=="" goto argsok
if /I "%~1"=="latest" goto argsok
if /I "%~1"=="pdf" goto argsok
echo thiran-note: the only extras are latest and pdf 1>&2
exit /b 2
:argsok
if "%~1"=="" (
	nvim --cmd "set shortmess+=A" --cmd "lua vim.g.thiran_dash_skip = true" --cmd "lua vim.g.thiran_skip_setup = true" --cmd "lua vim.g.thiran_note_standalone = true" +ThiranNote
) else (
	nvim --cmd "set shortmess+=A" --cmd "lua vim.g.thiran_dash_skip = true" --cmd "lua vim.g.thiran_skip_setup = true" --cmd "lua vim.g.thiran_note_standalone = true" "+ThiranNote %~1"
)
exit /b %ERRORLEVEL%
]]

local ZSH_HOOK = [=[
# thiran-note-shell
if [[ -f "$HOME/.local/share/thiran/note-inside.zsh" ]]; then
	source "$HOME/.local/share/thiran/note-inside.zsh"
fi
thiran-note() {
	local opener="$HOME/.local/share/thiran/note-open"
	if [[ -x $opener ]]; then
		"$opener" "$@"
		return $?
	fi
	printf '%s\n' "thiran-note: no floating terminal is configured. Pick one with :ThiranSetup." >&2
	return 1
}
if [[ -o interactive ]]; then
	thiran-note-widget() {
		BUFFER="thiran-note"
		zle accept-line
	}
	zle -N thiran-note-widget
	bindkey '^[n' thiran-note-widget
fi
]=]

local BASH_HOOK = [=[
# thiran-note-shell
if [ -f "$HOME/.local/share/thiran/note-inside.bash" ]; then
	. "$HOME/.local/share/thiran/note-inside.bash"
fi
thiran-note() {
	local opener="$HOME/.local/share/thiran/note-open"
	if [ -x "$opener" ]; then
		"$opener" "$@"
		return $?
	fi
	printf '%s\n' "thiran-note: no floating terminal is configured. Pick one with :ThiranSetup." >&2
	return 1
}
case $- in
*i*)
	if [ "${BASH_VERSINFO[0]:-0}" -ge 4 ]; then
		bind -x '"\en": thiran-note'
	fi
	;;
esac
]=]

local function install_shell()
	if vim.fn.has("win32") == 1 then
		return
	end
	local home = vim.fs.normalize(vim.env.HOME or vim.fn.expand("~"))
	local dir = vim.fs.joinpath(home, ".local", "share", "thiran")
	if vim.fn.mkdir(dir, "p") ~= 1 and vim.fn.isdirectory(dir) ~= 1 then
		return
	end
	local function write_hook(name, body)
		local path = vim.fs.joinpath(dir, name)
		local lines = vim.split(body:gsub("\n$", ""), "\n", { plain = true })
		local current = ""
		if vim.fn.filereadable(path) == 1 then
			current = table.concat(vim.fn.readfile(path), "\n")
		end
		if current ~= table.concat(lines, "\n") then
			vim.fn.writefile(lines, path)
		end
	end
	write_hook("note.zsh", ZSH_HOOK)
	write_hook("note.bash", BASH_HOOK)
	local function ensure(rc, line)
		if vim.fn.filereadable(rc) ~= 1 then
			return
		end
		local text = table.concat(vim.fn.readfile(rc), "\n")
		if text:find("thiran-note-shell", 1, true) then
			return
		end
		local lines = vim.fn.readfile(rc)
		lines[#lines + 1] = ""
		lines[#lines + 1] = line
		vim.fn.writefile(lines, rc)
	end
	local zsh_line = '[ -f "$HOME/.local/share/thiran/note.zsh" ] && source "$HOME/.local/share/thiran/note.zsh" # thiran-note-shell'
	local zshrc = vim.fs.joinpath(home, ".zshrc")
	if vim.fn.filereadable(zshrc) == 1 then
		local lines = vim.fn.readfile(zshrc)
		if lines[1] ~= zsh_line then
			local kept = {}
			for _, line in ipairs(lines) do
				if not line:find("thiran-note-shell", 1, true) then
					kept[#kept + 1] = line
				end
			end
			while kept[1] == "" do
				table.remove(kept, 1)
			end
			table.insert(kept, 1, zsh_line)
			table.insert(kept, 2, "")
			vim.fn.writefile(kept, zshrc)
		end
	end
	ensure(
		vim.fs.joinpath(home, ".bashrc"),
		'[ -f "$HOME/.local/share/thiran/note.bash" ] && . "$HOME/.local/share/thiran/note.bash" # thiran-note-shell'
	)
end

local function path_entries()
	local sep = vim.fn.has("win32") == 1 and ";" or ":"
	return vim.split(vim.env.PATH or "", sep, { plain = true, trimempty = true })
end

local function same_dir(left, right)
	return vim.fs.normalize(left) == vim.fs.normalize(right)
end

local function on_path(dir)
	for _, entry in ipairs(path_entries()) do
		if same_dir(entry, dir) then
			return true
		end
	end
	return false
end

local function can_write(dir)
	if vim.fn.mkdir(dir, "p") ~= 1 and vim.fn.isdirectory(dir) ~= 1 then
		return false
	end
	local probe = vim.fs.joinpath(dir, ".thiran-note-write")
	if vim.fn.writefile({ "" }, probe) ~= 0 then
		return false
	end
	vim.fn.delete(probe)
	return true
end

local function launcher_dir()
	local home = vim.fs.normalize(vim.env.HOME or vim.fn.expand("~"))
	local preferred = {
		vim.fs.joinpath(home, ".local", "bin"),
		vim.fs.joinpath(home, "bin"),
	}
	for _, dir in ipairs(preferred) do
		if on_path(dir) and can_write(dir) then
			return dir, true
		end
	end
	for _, entry in ipairs(path_entries()) do
		local dir = vim.fs.normalize(entry)
		if dir:sub(1, #home) == home and can_write(dir) then
			return dir, true
		end
	end
	local fallback = preferred[1]
	if can_write(fallback) then
		return fallback, on_path(fallback)
	end
end

local function write_launcher(dir, name, body, mode)
	local path = vim.fs.joinpath(dir, name)
	local current = ""
	if vim.fn.filereadable(path) == 1 then
		current = table.concat(vim.fn.readfile(path), "\n")
		if not current:find("thiran%-note", 1) then
			return path, false
		end
		if current:find("# thiran%-note", 1, false) or current:find("rem thiran%-note", 1, true) then
			-- ours, replace only when the text changed
		else
			return path, false
		end
	end
	local lines = vim.split(body:gsub("\n$", ""), "\n", { plain = true })
	if current ~= table.concat(lines, "\n") and vim.fn.writefile(lines, path) ~= 0 then
		return path, false
	end
	if mode then
		pcall(vim.uv.fs_chmod, path, mode)
	end
	return path, true
end

function M.install_command()
	install_shell()
	local dir, visible = launcher_dir()
	if not dir then
		return
	end
	local path, wrote
	if vim.fn.has("win32") == 1 then
		path, wrote = write_launcher(dir, "thiran-note.cmd", LAUNCHER_CMD)
	else
		path, wrote = write_launcher(dir, "thiran-note", LAUNCHER, tonumber("755", 8))
	end
	if wrote and not visible and not vim.g.thiran_note_path_warned then
		vim.g.thiran_note_path_warned = true
		vim.notify(
			"thiran-note is in " .. dir .. ". Add that folder to PATH. nvim +ThiranNote already works in any terminal.",
			vim.log.levels.INFO
		)
	end
	return path
end

function M.install()
	vim.api.nvim_create_user_command("ThiranNote", function(opts)
		if opts.args == "latest" then
			M.open_latest()
		elseif opts.args == "pdf" then
			local path = vim.api.nvim_buf_get_name(0)
			if not in_notes_dir(path) then
				path = M.today_path()
			end
			if not path or vim.fn.filereadable(path) ~= 1 then
				vim.notify("No daily note to convert.", vim.log.levels.INFO)
				return
			end
			M.build(path)
		else
			M.open()
		end
	end, {
		nargs = "?",
		complete = function()
			return { "latest", "pdf" }
		end,
		desc = "Open today's note, write its PDF, or open the latest PDF",
	})

	local bin = M.install_command()
	local ok, terminals = pcall(require, "thiran.config.terminals")
	if ok then
		terminals.apply(bin)
	end

	local cfg = M.settings()
	if not cfg.daily then
		return
	end

	vim.keymap.set("n", "<leader>nt", function()
		M.open()
	end, { desc = "Today's note" })
	vim.keymap.set("n", "<leader>np", function()
		M.open_latest()
	end, { desc = "Latest note PDF" })

	vim.api.nvim_create_autocmd("BufWritePost", {
		group = vim.api.nvim_create_augroup("thiran_notes", { clear = true }),
		callback = function(event)
			if in_notes_dir(event.match) then
				M.build(event.match)
			end
		end,
	})
end

return M
