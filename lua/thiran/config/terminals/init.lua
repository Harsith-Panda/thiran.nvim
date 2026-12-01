-- Where a note opens when you are not already in Neovim.
--
-- Each terminal is a file in this folder. Return a table with:
--   id, label, detail
--   available()  true when this machine can use it
--   apply(bin)   install its launcher
--   clear()      remove what apply installed
-- List it in environments below.
--
-- apply may write ~/.local/share/thiran/note-open. While that file is executable,
-- thiran-note runs it and leaves the current program alone.
-- apply may also write note-inside.zsh and note-inside.bash. Those are sourced
-- first, for a floating surface whose own shell should become the note.

local M = {}

M.environments = {
	require("thiran.config.terminals.ghostty"),
}

function M.known(id)
	for _, env in ipairs(M.environments) do
		if env.id == id then
			return env
		end
	end
end

function M.preferred()
	for _, env in ipairs(M.environments) do
		if env.available() then
			return env.id
		end
	end
end

function M.current()
	local saved = require("thiran.config.setup").get()
	if type(saved) == "table" and type(saved.terminal) == "string" and saved.terminal ~= "shell" then
		local env = M.known(saved.terminal)
		if env and env.available() then
			return env.id
		end
	end
	return M.preferred()
end

function M.label(id)
	local env = M.known(id)
	if env then
		return env.label
	end
	return "later"
end

function M.choices()
	local out = {}
	for _, env in ipairs(M.environments) do
		if env.available() then
			out[#out + 1] = { id = env.id, label = env.label }
		end
	end
	return out
end

local function testing()
	return type(vim.g.thiran_setup_dir) == "string" and vim.g.thiran_setup_dir ~= ""
end

function M.apply(bin)
	if testing() then
		return
	end
	local saved = require("thiran.config.setup").get()
	if type(saved) ~= "table" or saved.completed ~= true then
		return
	end
	if type(bin) ~= "string" or bin == "" then
		local found = vim.fn.exepath("thiran-note")
		bin = found ~= "" and found or nil
	end
	local id = M.current()
	for _, env in ipairs(M.environments) do
		if env.id ~= id and env.clear then
			env.clear()
		end
	end
	local env = id and M.known(id)
	if env and env.apply then
		env.apply(bin)
	end
end

return M
