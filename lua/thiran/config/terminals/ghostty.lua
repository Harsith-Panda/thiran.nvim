-- Ghostty's quick terminal, centered over the program that is already running.
-- Command-Shift-N toggles it. The program underneath is not paused.
-- Copy this file for another terminal: write note-open, and note-inside when
-- that terminal's floating surface is a shell.

local M = {}

M.id = "ghostty"
M.label = "Ghostty"
M.detail = "A floating window. The program underneath keeps running."

local MARK = "thiran-note-ghostty"
local START = "# " .. MARK
local END = "# " .. MARK .. "-end"

local BLOCK = {
	START,
	"keybind = super+shift+n=toggle_quick_terminal",
	"quick-terminal-position = center",
	"quick-terminal-size = 58%,64%",
	"quick-terminal-autohide = false",
	"quick-terminal-animation-duration = 0",
	END,
}

function M.available()
	if vim.fn.isdirectory("/Applications/Ghostty.app") == 1 then
		return true
	end
	return vim.fn.executable("ghostty") == 1
end

local function home()
	return vim.fs.normalize(vim.env.HOME or vim.fn.expand("~"))
end

local function share()
	return vim.fs.joinpath(home(), ".local", "share", "thiran")
end

local function sh_quote(text)
	return "'" .. tostring(text):gsub("'", "'\\''") .. "'"
end

local function configs()
	local paths = { vim.fs.joinpath(home(), ".config", "ghostty", "config") }
	local dotfiles = vim.fs.joinpath(home(), ".dotfiles-public", "ghostty", ".config", "ghostty", "config")
	if vim.fn.filereadable(dotfiles) == 1 then
		paths[#paths + 1] = dotfiles
	end
	return paths
end

local function read_lines(path)
	if vim.fn.filereadable(path) ~= 1 then
		return {}
	end
	return vim.fn.readfile(path)
end

local function without_block(lines)
	local out = {}
	local skipping = false
	for _, line in ipairs(lines) do
		if line == START then
			skipping = true
		elseif skipping then
			if line == END then
				skipping = false
			end
		else
			out[#out + 1] = line
		end
	end
	while out[#out] == "" do
		out[#out] = nil
	end
	return out
end

local function write_config(path, lines)
	local parent = vim.fs.dirname(path)
	if vim.fn.mkdir(parent, "p") ~= 1 and vim.fn.isdirectory(parent) ~= 1 then
		return
	end
	vim.fn.writefile(lines, path)
end

local function install_config()
	for _, path in ipairs(configs()) do
		local lines = without_block(read_lines(path))
		if #lines > 0 then
			lines[#lines + 1] = ""
		end
		for _, line in ipairs(BLOCK) do
			lines[#lines + 1] = line
		end
		lines[#lines + 1] = ""
		write_config(path, lines)
	end
end

local function remove_config()
	for _, path in ipairs(configs()) do
		local lines = read_lines(path)
		local has = false
		for _, line in ipairs(lines) do
			if line == START then
				has = true
				break
			end
		end
		if has then
			local stripped = without_block(lines)
			stripped[#stripped + 1] = ""
			write_config(path, stripped)
		end
	end
end

local function write_text(path, body, mode)
	local lines = vim.split(body:gsub("\n$", ""), "\n", { plain = true })
	vim.fn.writefile(lines, path)
	if mode then
		pcall(vim.uv.fs_chmod, path, mode)
	end
end

local function owned(path)
	if vim.fn.filereadable(path) ~= 1 then
		return false
	end
	return table.concat(vim.fn.readfile(path), "\n"):find(MARK, 1, true) ~= nil
end

function M.apply(bin)
	if vim.fn.mkdir(share(), "p") ~= 1 and vim.fn.isdirectory(share()) ~= 1 then
		return
	end
	bin = bin or vim.fs.joinpath(home(), ".local", "bin", "thiran-note")
	local quoted = sh_quote(bin)
	write_text(vim.fs.joinpath(share(), "note-open"), string.format(
		[[#!/bin/sh
# %s
# Ask Ghostty for the floating note. The current program keeps running.
if [ "${1:-}" = "latest" ] || [ "${1:-}" = "pdf" ]; then
	exec %s "$@"
fi
ghostty=""
if [ -x /Applications/Ghostty.app/Contents/MacOS/ghostty ]; then
	ghostty=/Applications/Ghostty.app/Contents/MacOS/ghostty
elif command -v ghostty >/dev/null 2>&1; then
	ghostty=$(command -v ghostty)
fi
if [ -z "$ghostty" ]; then
	printf '%%s\n' "thiran-note: Ghostty is not installed." >&2
	exit 127
fi
"$ghostty" +toggle-quick-terminal >/dev/null 2>&1
status=$?
if [ "$status" -ne 0 ]; then
	printf '%%s\n' "thiran-note: restart Ghostty, then press Command-Shift-N." >&2
	exit "$status"
fi
exit 0
]],
		MARK,
		quoted
	), tonumber("755", 8))
	local inside = string.format(
		[[# %s
if [ -n "${GHOSTTY_QUICK_TERMINAL:-}" ]; then
	exec %s "$@"
fi
]],
		MARK,
		quoted
	)
	write_text(vim.fs.joinpath(share(), "note-inside.zsh"), inside)
	write_text(vim.fs.joinpath(share(), "note-inside.bash"), inside)
	install_config()
end

function M.clear()
	for _, name in ipairs({ "note-open", "note-inside.zsh", "note-inside.bash" }) do
		local path = vim.fs.joinpath(share(), name)
		if owned(path) then
			vim.fn.delete(path)
		end
	end
	remove_config()
end

return M
