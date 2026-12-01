-- Answers from the first-launch window.
--
-- They live in Neovim's data directory, not in this repository.
-- :ThiranSetup opens the window again. :ThiranSetup reset forgets the answers.
-- :ThiranSetup test walks the same screens and writes nothing.

local M = {}

local cache

local function dir()
	if type(vim.g.thiran_setup_dir) == "string" and vim.g.thiran_setup_dir ~= "" then
		return vim.fs.normalize(vim.g.thiran_setup_dir)
	end
	return vim.fs.normalize(vim.fn.stdpath("data") .. "/thiran")
end

local function file()
	return dir() .. "/setup.json"
end

local function testing()
	return type(vim.g.thiran_setup_dir) == "string" and vim.g.thiran_setup_dir ~= ""
end

function M.get()
	if cache == false then
		return nil
	end
	if type(cache) == "table" then
		return vim.deepcopy(cache)
	end

	if vim.fn.filereadable(file()) ~= 1 then
		cache = false
		return nil
	end
	local ok, decoded = pcall(vim.json.decode, table.concat(vim.fn.readfile(file()), "\n"))
	if not ok or type(decoded) ~= "table" then
		cache = false
		return nil
	end
	cache = decoded
	return vim.deepcopy(cache)
end

function M.completed()
	local saved = M.get()
	return type(saved) == "table" and saved.completed == true
end

function M.bool(name, fallback)
	local saved = M.get()
	if type(saved) ~= "table" or saved.completed ~= true or type(saved[name]) ~= "boolean" then
		return fallback
	end
	return saved[name]
end

function M.border(fallback)
	local saved = M.get()
	if type(saved) ~= "table" or saved.completed ~= true then
		return fallback
	end
	if saved.border == "single" or saved.border == "rounded" then
		return saved.border
	end
	return fallback
end

function M.wants(id)
	local saved = M.get()
	if type(saved) ~= "table" or saved.completed ~= true or type(saved.agents) ~= "table" then
		return false
	end
	return vim.tbl_contains(saved.agents, id)
end

function M.apply_env()
	if type(vim.env.GEMINI_API_KEY) == "string" and vim.env.GEMINI_API_KEY ~= "" then
		return
	end
	local key_file = dir() .. "/gemini.key"
	if vim.fn.filereadable(key_file) ~= 1 then
		return
	end
	local line = vim.fn.readfile(key_file)[1]
	if type(line) == "string" and line ~= "" then
		vim.env.GEMINI_API_KEY = line
	end
end

function M.provider()
	M.apply_env()
	local saved = M.get()
	if type(saved) ~= "table" or saved.completed ~= true then
		return "cursor"
	end
	local agent = saved.default_agent
	if agent == "cursor" or agent == "claude" or agent == "openai" then
		return agent
	end
	if agent == "gemini" then
		if type(vim.env.GEMINI_API_KEY) == "string" and vim.env.GEMINI_API_KEY ~= "" then
			return "gemini"
		end
		if vim.fn.executable("gemini") == 1 then
			return "gemini-cli"
		end
		return "gemini"
	end
	return "cursor"
end

function M.write_gemini_key(key)
	key = vim.trim(key or "")
	if key == "" then
		return
	end
	vim.fn.mkdir(dir(), "p")
	local key_file = dir() .. "/gemini.key"
	vim.fn.writefile({ key }, key_file)
	pcall(vim.uv.fs_chmod, key_file, tonumber("600", 8))
	vim.env.GEMINI_API_KEY = key
end

function M.write_vault(path)
	if testing() or type(path) ~= "string" or vim.trim(path) == "" then
		return
	end
	local vault = vim.fn.stdpath("config") .. "/lua/thiran/config/vault.lua"
	local lines = {
		"-- Written by :ThiranSetup. This file is gitignored.",
		"return {",
		"\tworkspaces = {",
		"\t\t{",
		'\t\t\tname = "notes",',
		"\t\t\tpath = " .. string.format("%q", path) .. ",",
		"\t\t},",
		"\t},",
		"}",
		"",
	}
	vim.fn.writefile(lines, vault)
	package.loaded["thiran.config.vault"] = nil
end

function M.save(data)
	data.version = 1
	data.completed = true
	vim.fn.mkdir(dir(), "p")
	vim.fn.writefile({ vim.json.encode(data) }, file())
	cache = vim.deepcopy(data)
	if data.notes and type(data.vault) == "string" then
		M.write_vault(data.vault)
	end

	local theme = package.loaded["thiran.config.theme"]
	if type(theme) == "table" and (data.border == "single" or data.border == "rounded") then
		theme.border = data.border
	end
	local notebooks = package.loaded["thiran.config.notebooks"]
	if type(notebooks) == "table" and type(data.notebooks) == "boolean" then
		notebooks.enabled = data.notebooks
	end
	local markdown = package.loaded["thiran.config.markdown"]
	if type(markdown) == "table" and type(data.notes) == "boolean" then
		markdown.enabled = data.notes
	end
	local ok, terminals = pcall(require, "thiran.config.terminals")
	if ok and type(terminals.apply) == "function" then
		terminals.apply()
	end
end

function M.reset()
	cache = false
	if vim.fn.filereadable(file()) == 1 then
		vim.fn.delete(file())
	end
end

function M.install()
	M.apply_env()
	vim.api.nvim_create_user_command("ThiranSetup", function(opts)
		local onboard = require("thiran.config.onboard")
		if opts.args == "reset" then
			M.reset()
			onboard.open()
		elseif opts.args == "test" then
			onboard.open({ dry = true })
		else
			onboard.open()
		end
	end, {
		nargs = "?",
		complete = function()
			return { "reset", "test" }
		end,
		desc = "Set agents, notes, and notebooks",
	})

	vim.api.nvim_create_autocmd("UIEnter", {
		once = true,
		group = vim.api.nvim_create_augroup("thiran_setup_once", { clear = true }),
		callback = function()
			if vim.g.thiran_skip_setup or #vim.api.nvim_list_uis() == 0 or M.completed() then
				return
			end
			vim.schedule(function()
				require("thiran.config.onboard").open()
			end)
		end,
	})
end

return M
