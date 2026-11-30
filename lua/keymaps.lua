-- Leader is Space, set before plugins load.
-- Left Option is Alt inside Ghostty, so Option-s and Option-w reach Neovim.
-- w and wq are left as motion and the command line. They are not these shortcuts.

local function map(mode, lhs, rhs, desc, opts)
	vim.keymap.set(mode, lhs, rhs, vim.tbl_extend("force", { silent = true, desc = desc }, opts or {}))
end

local function save_file()
	vim.cmd("write")
end

-- One window: close the buffer and stay in Neovim.
-- A split: close this window and keep the buffer.
local function close_window_or_buffer()
	local wins = vim.api.nvim_tabpage_list_wins(0)
	local count = 0
	for _, win in ipairs(wins) do
		if vim.api.nvim_win_get_config(win).relative == "" then
			count = count + 1
		end
	end
	if count > 1 then
		vim.cmd("close")
		return
	end
	local ok, err = pcall(vim.cmd, "bdelete")
	if not ok then
		vim.notify("Unsaved changes. Option-s saves. :bd! discards them.\n" .. tostring(err), vim.log.levels.WARN)
	end
end

local function quit_nvim()
	vim.cmd("confirm qa")
end

map({ "n", "i", "v" }, "<M-s>", save_file, "Save file")
map({ "n", "i" }, "<M-w>", close_window_or_buffer, "Close window or buffer")
map({ "n", "i", "v" }, "<M-q>", quit_nvim, "Quit Neovim")

-- A bare Esc still leaves insert and closes popups. It also clears the search highlight.
map("n", "<Esc>", function()
	if vim.v.hlsearch == 1 then
		vim.cmd("nohlsearch")
	end
	return "<Esc>"
end, "Clear search highlights", { expr = true })

-- Registered at startup, so Space a is a chord and not the insert command.
map("n", "<leader>aa", function()
	require("lazy").load({ plugins = { "avante.nvim" } })
	require("avante.api").ask()
end, "Open chat")

map({ "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", "Down (wrap-aware)", { expr = true })
map({ "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", "Up (wrap-aware)", { expr = true })

map("n", "<C-d>", "<C-d>zz", "Scroll down and center")
map("n", "<C-u>", "<C-u>zz", "Scroll up and center")
map("n", "n", "nzzzv", "Next search result centered")
map("n", "N", "Nzzzv", "Previous search result centered")

map("n", "<C-h>", "<C-w>h", "Focus left window")
map("n", "<C-j>", "<C-w>j", "Focus lower window")
map("n", "<C-k>", "<C-w>k", "Focus upper window")
map("n", "<C-l>", "<C-w>l", "Focus right window")

map("n", "<C-Up>", "<cmd>resize +2<CR>", "Increase window height")
map("n", "<C-Down>", "<cmd>resize -2<CR>", "Decrease window height")
map("n", "<C-Left>", "<cmd>vertical resize -2<CR>", "Decrease window width")
map("n", "<C-Right>", "<cmd>vertical resize +2<CR>", "Increase window width")

map("n", "<leader>wv", "<C-w>v", "Split window vertically")
map("n", "<leader>ws", "<C-w>s", "Split window horizontally")
map("n", "<leader>|", "<C-w>v", "Split window vertically")
map("n", "<leader>-", "<C-w>s", "Split window horizontally")
map("n", "<S-l>", "<cmd>bnext<CR>", "Next buffer")
map("n", "<S-h>", "<cmd>bprevious<CR>", "Previous buffer")

map("v", "<", "<gv", "Indent left")
map("v", ">", ">gv", "Indent right")
map("v", "J", ":m '>+1<CR>gv=gv", "Move selection down")
map("v", "K", ":m '<-2<CR>gv=gv", "Move selection up")

map("x", "<leader>p", [["_dP]], "Paste without yanking replaced text")

-- Shift-v then y copies the lines. The same yank is on the system clipboard.
vim.opt.clipboard = "unnamedplus"

map(
	"n",
	"<leader>sr",
	[[:%s/\<<C-r><C-w>\>/<C-r><C-w>/gI<Left><Left><Left>]],
	"Replace word under cursor",
	{ silent = false }
)
