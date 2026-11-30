-- Chat and inline edit.
--
-- Cursor is the default. Claude, Gemini, and GPT stay available beside it.
-- Each one keeps its own login, so signing into one does not sign the others out.
-- Nothing in this file is a personal path or a key.
--
--   agent login              Cursor, once, in a terminal
--   :Avante claude login     Claude Pro or Max
--   :Avante chatgpt login    ChatGPT
--   GEMINI_API_KEY           Gemini, or a logged-in `gemini` CLI
--   :ThiranSetup             choose these again. The first launch asks on its own.
--
-- The chat does not attach the current file on its own. Tools ask before
-- they read or change files, and they skip gitignored files. Prompt text is
-- not written to disk. A selection is sent only when you ask Avante to edit it.
-- Chats are stored per project directory. A new chat keeps the previous one.
--
-- Keys, with Space as the leader. Space a opens the list.
--   Space a a   open the chat, or jump to it
--   Space a t   hide the chat
--   Space a n   new chat in this project
--   Space a h   previous chats in this project
--   Space a o   choose who answers, sign in, or change mode and model
--   Space a e   edit the selected lines (visual mode)
--   Space a c   add the file you are editing
--   Space a S   stop the reply
--   Ctrl-Shift-s  submit. The statusline says "submit".
--   za or Enter on a thought opens or closes it
--
-- Space in the prompt types a space. Leader keys run after Esc.
--   @           in the chat, attach a file from disk, including an image
--
-- The usage line under the prompt uses the same agent login as Pi and
-- OpenCode, so the Cursor app does not have to be open. Space a u refreshes it.

local function agent_command()
	local on_path = vim.fn.exepath("agent")
	if on_path ~= "" then
		return on_path
	end
	-- Cursor's documented install location, for people whose shell PATH
	-- does not include it yet.
	local fallback = vim.fs.normalize("~/.local/bin/agent")
	if vim.fn.executable(fallback) == 1 then
		return fallback
	end
	return "agent"
end

---@type LazySpec
return {
	{
		"yetone/avante.nvim",
		event = "VeryLazy",
		version = false,
		init = function()
			require("thiran.config.avante_native").install()
		end,
		-- Cursor goes through Avante's ACP library. That library is Rust, so the
		-- build needs cargo. rustup's default install is used when it is not on PATH.
		build = function(plugin)
			local cargo = vim.fn.exepath("cargo")
			if cargo == "" then
				local fallback = vim.fs.normalize("~/.cargo/bin/cargo")
				if vim.fn.executable(fallback) == 1 then
					cargo = fallback
				end
			end
			if cargo == "" then
				error("Avante needs Rust. Install it from https://rustup.rs, then restart Neovim.")
			end
			-- Keep the build inside the plugin directory. A redirected Cargo
			-- target dir makes `make` look for libraries that were written elsewhere.
			local env = vim.fn.environ()
			env.CARGO_TARGET_DIR = nil
			env.PATH = vim.fn.fnamemodify(cargo, ":h") .. ":" .. (env.PATH or "")
			local result = vim.system({ "make" }, {
				cwd = plugin.dir,
				env = env,
			}):wait()
			if result.code ~= 0 then
				error(result.stderr ~= "" and result.stderr or result.stdout)
			end
		end,
		dependencies = {
			"nvim-lua/plenary.nvim",
			"MunifTanjim/nui.nvim",
			"nvim-tree/nvim-web-devicons",
			{ "ColinKennedy/mega.cmdparse", dependencies = { "ColinKennedy/mega.logging" } },
			{
				-- Clipboard images and drag-and-drop into the chat.
				-- Avante stores pasted images under Neovim's state directory.
				"HakonHarnes/img-clip.nvim",
				opts = {
					default = {
						embed_image_as_base64 = false,
						prompt_for_file_name = false,
						dir_path = vim.fn.stdpath("cache") .. "/img-clip",
						relative_to_current_file = false,
						use_absolute_path = true,
						drag_and_drop = {
							insert_mode = true,
						},
					},
				},
			},
		},
		opts = function()
			local preferences = require("thiran.config.setup")
			local command = agent_command()
			local provider = preferences.provider()
			if preferences.wants("cursor") and vim.fn.executable(command) == 0 then
				vim.schedule(function()
					vim.notify(
						"Cursor needs the agent CLI. Install it, then run `agent login`.",
						vim.log.levels.WARN
					)
				end)
			end

			return {
				provider = provider,
				mode = "agentic",
				-- Claude and ChatGPT use Avante's own subscription login.
				-- An API key in the environment still works if auth_type is changed
				-- to "api_key". Gemini uses GEMINI_API_KEY, and falls back to the
				-- Gemini CLI when that variable is unset.
				providers = {
					claude = {
						auth_type = "subscription",
					},
					openai = {
						auth_type = "subscription",
					},
				},
				acp_providers = {
					cursor = {
						command = command,
						args = { "acp" },
						auth_method = "cursor_login",
						env = {
							HOME = os.getenv("HOME"),
							PATH = os.getenv("PATH"),
						},
					},
					-- Avante's built-in Claude Code entry skips the permission prompt.
					-- This config asks before the agent reads or edits.
					["claude-code"] = {
						env = {
							ACP_PERMISSION_MODE = "default",
						},
					},
				},
				behaviour = {
					auto_suggestions = false,
					auto_apply_diff_after_generation = false,
					support_paste_from_clipboard = true,
					enable_token_counting = false,
					-- Opening the chat must not upload the buffer by itself.
					auto_add_current_file = false,
					-- Keep histories separated per-project directory (better UX when
					-- you juggle multiple repos with multiple chat sessions).
					use_cwd_as_project_root = true,
					-- The agent asks before it reads or edits the project.
					auto_approve_tool_permissions = false,
					allow_access_to_git_ignored_files = false,
					confirmation_ui_style = "inline_buttons",
				},
				-- Prompts can contain source. Leave them out of the cache.
				prompt_logger = {
					enabled = false,
				},
				selection = {
					enabled = true,
					hint_display = "delayed",
				},
				windows = {
					position = "right",
					width = 35,
					sidebar_header = {
						enabled = true,
						align = "left",
						rounded = require("thiran.config.theme").border == "rounded",
						include_model = true,
					},
					edit = {
						border = require("thiran.config.theme").border,
						start_insert = true,
					},
					ask = {
						floating = false,
						start_insert = true,
						border = require("thiran.config.theme").border,
					},
				},
				mappings = {
					ask = "<leader>aa",
					new_ask = "<leader>an",
					edit = "<leader>ae",
					select_history = "<leader>ah",
					-- These stay available, just off the Space a menu.
					zen_mode = "<F13>",
					focus = "<F15>",
					toggle = {
						default = "<leader>at",
						debug = "<F16>",
						selection = "<F17>",
						suggestion = "<F18>",
						repomap = "<F19>",
					},
					files = {
						add_all_buffers = "<F20>",
					},
					submit = {
						normal = "<CR>",
						-- Ctrl-s is claimed by the system. Shift keeps submit off that key.
						insert = "<C-S-s>",
					},
					select_acp_mode = "<leader>am",
					select_acp_model = "<leader>aM",
				},
				-- Attach a file with the picker this config already uses.
				selector = {
					provider = "telescope",
				},
				file_selector = {
					provider = "telescope",
				},
				input = {
					provider = "native",
				},
			}
		end,
		config = function(_, opts)
			local native = require("thiran.config.avante_native")
			native.install()
			-- The two errors in the chat were saved there. Drop them, and drop
			-- the session id, before Avante opens that history.
			native.forget_dead_sessions()
			require("avante").setup(opts)
			-- Avante draws "<C-S-s>: submit" in a float that follows the cursor
			-- and covers the prompt. The statusline carries that hint instead.
			do
				local PromptInput = require("avante.ui.prompt_input")
				if not PromptInput._thiran_no_submit_float then
					PromptInput._thiran_no_submit_float = true
					function PromptInput:show_shortcuts_hints()
						self:close_shortcuts_hints()
					end
				end
				local Sidebar = require("avante.sidebar")
				if not Sidebar._thiran_no_submit_float then
					Sidebar._thiran_no_submit_float = true
					function Sidebar:show_input_hint()
						self:close_input_hint()
					end
				end
			end
			require("thiran.theme").avante()
			require("thiran.config.avante_model").install()

			-- Cursor drops a session when its agent process exits. Avante then
			-- reports that as invalid input and stops. Treat it as a missing
			-- session so the chat starts a new one.
			local acp = require("avante.libs.acp_client")
			local load_session = acp.load_session
			function acp:load_session(session_id, cwd, mcp_servers, callback, opts)
				return load_session(self, session_id, cwd, mcp_servers, function(result, err)
					local detail = ""
					if type(err) == "table" then
						if type(err.data) == "table" and type(err.data.message) == "string" then
							detail = err.data.message
						elseif type(err.message) == "string" then
							detail = err.message
						end
						detail = detail:lower()
						if detail:find("session", 1, true) and detail:find("not found", 1, true) then
							err.kind = "not_found"
						end
					end
					callback(result, err)
				end, opts)
			end

			vim.api.nvim_create_augroup("thiran_avante_model", { clear = true })
			for _, win in ipairs(vim.api.nvim_list_wins()) do
				local ok_bar, bar = pcall(vim.api.nvim_get_option_value, "winbar", { win = win })
				if ok_bar and type(bar) == "string" and bar:find("Avante", 1, true) then
					vim.api.nvim_set_option_value("winbar", "", { win = win })
				end
			end

			require("thiran.config.cursor_usage").attach()
			require("thiran.config.avante_thoughts").attach()

			vim.api.nvim_create_autocmd("FileType", {
				group = vim.api.nvim_create_augroup("thiran_avante_insert_space", { clear = true }),
				pattern = "AvanteInput",
				callback = function(ev)
					-- Leader is Space. Without nowait, insert mode waits to see if a
					-- leader chord follows, so a typed space appears late.
					vim.keymap.set("i", "<Space>", "<Space>", { buffer = ev.buf, nowait = true })
				end,
			})

			vim.keymap.set("n", "<leader>au", function()
				require("thiran.config.cursor_usage").refresh(true)
			end, { desc = "Refresh Cursor usage" })

			vim.keymap.set("n", "<leader>ap", function()
				local filetype = vim.bo.filetype
				if filetype ~= "AvanteInput" and filetype ~= "Avante" then
					vim.notify("Focus the Avante input, then paste the image.", vim.log.levels.INFO)
					return
				end
				require("avante.clipboard").paste_image()
			end, { desc = "Avante: Paste clipboard image" })

			local function has_files(dir)
				local handle = vim.uv.fs_scandir(dir)
				if not handle then
					return false
				end
				return vim.uv.fs_scandir_next(handle) ~= nil
			end

			local function switch_provider(name)
				local ok_switch, err = pcall(function()
					require("avante.api").switch_provider(name)
				end)
				if not ok_switch then
					vim.notify("Could not switch to " .. name .. ".\n" .. tostring(err), vim.log.levels.WARN)
				end
			end

			local function login_current()
				local provider = require("avante.config").provider
				if provider == "claude" then
					vim.cmd("Avante claude login")
				elseif provider == "openai" then
					vim.cmd("Avante chatgpt login")
				elseif provider == "cursor" then
					vim.notify("Cursor stays logged in through the CLI. Run `agent login` in a terminal.", vim.log.levels.INFO)
				elseif provider == "gemini" or provider == "gemini-cli" then
					vim.notify(
						"Gemini uses GEMINI_API_KEY, or the Gemini CLI. Run `gemini` once to log that CLI in.",
						vim.log.levels.INFO
					)
				else
					vim.notify("No login command for " .. provider .. ".", vim.log.levels.INFO)
				end
			end

			local function active_id(provider)
				if provider == "gemini-cli" then
					return "gemini"
				end
				return provider
			end

			local function offer_login(label, login)
				local choice = vim.fn.confirm("Sign in to " .. label .. " now?", "&Sign in\n&Not now", 1)
				if choice == 1 then
					login()
				end
			end

			local function choose_model()
				local current = active_id(require("avante.config").provider)
				local items = {
					{ id = "cursor", label = "Cursor" },
					{ id = "claude", label = "Claude" },
					{ id = "gemini", label = "Gemini" },
					{ id = "openai", label = "GPT" },
					{ id = "login", label = "Sign in" },
					{ id = "mode", label = "Change mode" },
					{ id = "model", label = "Change model" },
				}
				vim.ui.select(items, {
					prompt = "Chat",
					format_item = function(item)
						if item.id == current then
							return item.label .. "  · current"
						end
						return item.label
					end,
				}, function(item)
					if not item then
						return
					end
					if item.id == "cursor" then
						switch_provider("cursor")
						vim.notify("Using Cursor.", vim.log.levels.INFO)
					elseif item.id == "claude" then
						switch_provider("claude")
						local home = vim.fn.stdpath("data") .. "/avante/claude-cloak/anthropic-oauth"
						if has_files(home) then
							vim.notify("Using Claude.", vim.log.levels.INFO)
						else
							offer_login("Claude", function()
								vim.cmd("Avante claude login")
							end)
						end
					elseif item.id == "gemini" then
						local key = os.getenv("GEMINI_API_KEY")
						if type(key) == "string" and key ~= "" then
							switch_provider("gemini")
							vim.notify("Using Gemini.", vim.log.levels.INFO)
						elseif vim.fn.executable("gemini") == 1 then
							switch_provider("gemini-cli")
							vim.notify("Using Gemini through the CLI login.", vim.log.levels.INFO)
						else
							vim.notify(
								"Set GEMINI_API_KEY, or install the Gemini CLI and run `gemini` to sign in.",
								vim.log.levels.WARN
							)
						end
					elseif item.id == "openai" then
						switch_provider("openai")
						local home = vim.fn.stdpath("data") .. "/avante/chatgpt"
						if has_files(home) then
							vim.notify("Using GPT.", vim.log.levels.INFO)
						else
							offer_login("ChatGPT", function()
								vim.cmd("Avante chatgpt login")
							end)
						end
					elseif item.id == "login" then
						login_current()
					elseif item.id == "mode" then
						local config = require("avante.config")
						if config.acp_providers[config.provider] then
							require("avante.api").select_acp_mode()
						else
							vim.notify(
								"Mode is for Cursor and the Gemini CLI. Use Change model for Claude and GPT.",
								vim.log.levels.INFO
							)
						end
					elseif item.id == "model" then
						local config = require("avante.config")
						if config.acp_providers[config.provider] then
							require("avante.api").select_acp_model()
						else
							require("avante.api").select_model(false)
						end
					end
				end)
			end

			vim.keymap.set("n", "<leader>ao", choose_model, { desc = "Choose model" })

			local ok, wk = pcall(require, "which-key")
			if ok then
				wk.add({
					{ "<leader>a", group = "Chat" },
					{ "<leader>aa", desc = "Open chat" },
					{ "<leader>at", desc = "Hide chat" },
					{ "<leader>an", desc = "New chat" },
					{ "<leader>ah", desc = "Previous chats" },
					{ "<leader>ao", desc = "Choose model" },
					{ "<leader>ae", desc = "Edit selection", mode = "v" },
					{ "<leader>aS", desc = "Stop" },
					{ "<leader>ar", desc = "Reload chat" },
					{ "<leader>am", desc = "Change mode" },
					{ "<leader>aM", desc = "Change model" },
					{ "<leader>ac", desc = "Add this file" },
					{ "<leader>ap", desc = "Paste image" },
					{ "<leader>au", desc = "Cursor usage" },
				})
			end
		end,
	},
}
