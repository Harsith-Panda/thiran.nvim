-- The chat header learns the model from the Cursor agent after that process
-- starts. The same choice is already in Cursor's local config, so the header
-- can show it on the first paint and replace it when the live session answers.

local M = {}

local memory = {}

local function read_json(path)
  if vim.fn.filereadable(path) == 0 then
    return
  end
  local ok, data = pcall(vim.json.decode, table.concat(vim.fn.readfile(path), "\n"))
  if ok and type(data) == "table" then
    return data
  end
end

local function variant_from_cli(data)
  local selected = data.selectedModel
  if type(selected) ~= "table" or type(selected.modelId) ~= "string" or selected.modelId == "" then
    return
  end
  local params = {}
  if type(selected.parameters) == "table" then
    for _, param in ipairs(selected.parameters) do
      if type(param) == "table" and param.id and param.value ~= nil then
        table.insert(params, tostring(param.id) .. "=" .. tostring(param.value))
      end
    end
  end
  if #params == 0 then
    return selected.modelId
  end
  return selected.modelId .. "[" .. table.concat(params, ",") .. "]"
end

local function cursor_model_from_config()
  local acp = read_json(vim.fs.normalize("~/.cursor/acp-config.json"))
  local model = acp and acp.selectedModelVariantId
  if type(model) ~= "string" or model == "" then
    local cli = read_json(vim.fs.normalize("~/.cursor/cli-config.json"))
    model = cli and variant_from_cli(cli)
  end
  if type(model) ~= "string" or model == "" then
    return
  end
  return model
end

local function cache_path()
  return vim.fn.stdpath("cache") .. "/thiran-avante-model.json"
end

---@return table<string, {model: string, mode: string}>, string|nil, string|nil
-- For backward compatibility: if you still have the old single-entry format
-- (`{ model=..., mode=... }`), return it as legacy model/mode.
local function read_cache()
  local path = cache_path()
  if vim.fn.filereadable(path) == 0 then
    return {}, nil, nil
  end
  local ok, data = pcall(vim.json.decode, table.concat(vim.fn.readfile(path), "\n"))
  if not ok or type(data) ~= "table" then
    return {}, nil, nil
  end

  -- Legacy format
  if type(data.model) == "string" and type(data.mode) == "string" then
    return {}, data.model, data.mode
  end

  return data, nil, nil
end

local function write_cache(entries)
  local path = cache_path()
  pcall(vim.fn.writefile, { vim.json.encode(entries) }, path)
end

local function project_key(project_root, provider)
  provider = (type(provider) == "string" and provider ~= "") and provider or "cursor"
  project_root = (type(project_root) == "string" and project_root ~= "") and vim.fs.normalize(project_root) or ""
  return provider .. "::" .. project_root
end

function M.current(project_root, provider)
  provider = (type(provider) == "string" and provider ~= "") and provider or "cursor"
  local key = project_key(project_root, provider)
  local entry = memory[key]

  local stamp
  if provider == "cursor" then
    local path = vim.fs.normalize("~/.cursor/acp-config.json")
    local stat = vim.uv.fs_stat(path)
    stamp = stat and stat.mtime.sec or 0
    if entry and entry.stamp == stamp and entry.model then
      return entry.model, entry.mode
    end
  elseif entry and entry.model then
    return entry.model, entry.mode
  end

  local cache_entries, legacy_model, legacy_mode = read_cache()
  local saved = cache_entries[key]
  local model = saved and saved.model or nil
  local mode = saved and saved.mode or nil

  if (type(model) ~= "string" or model == "") then
    if provider == "cursor" then
      model = cursor_model_from_config()
    end
    if (type(mode) ~= "string" or mode == "") then
      mode = legacy_mode
    end
  end

  if type(model) ~= "string" or model == "" then
    return entry and entry.model, entry and entry.mode
  end
  if type(mode) ~= "string" or mode == "" then
    mode = "agent"
  end

  memory[key] = { model = model, mode = mode, stamp = stamp }
  return model, mode
end

function M.remember(project_root, provider, model, mode)
  if type(model) ~= "string" or model == "" then
    return
  end

  local key = project_key(project_root, provider)
  local effective_mode = (type(mode) == "string" and mode ~= "") and mode or "agent"
  local prev = memory[key]
  if (type(mode) ~= "string" or mode == "") and prev and type(prev.mode) == "string" then
    effective_mode = prev.mode
  end

  memory[key] = { model = model, mode = effective_mode, stamp = nil }

  local entries = read_cache()
  entries[key] = { model = model, mode = effective_mode }
  write_cache(entries)
end

local function live_choice(sidebar)
  local options = sidebar.acp_client and sidebar.acp_client.config_options
  if type(options) ~= "table" then
    return
  end
  local model, mode
  for _, opt in ipairs(options) do
    if type(opt) == "table" and type(opt.currentValue) == "string" and opt.currentValue ~= "" then
      if opt.category == "model" then
        model = opt.currentValue
      elseif opt.category == "mode" then
        mode = opt.currentValue
      end
    end
  end
  if model then
    return model, mode
  end
end

local function show_cached(winid, provider, model, mode)
  local Utils = require("avante.utils")
  local label = (provider or "cursor") .. " | " .. (mode or "agent") .. " | " .. model
  local function segment(text, highlight)
    return "%#" .. highlight .. "#" .. text
  end
  local pill
  if require("thiran.config.theme").border == "rounded" then
    pill = segment(Utils.icon("", "『"), "AvanteReversedTitle")
      .. segment(label, "AvanteTitle")
      .. segment(Utils.icon("", "』"), "AvanteReversedTitle")
  else
    pill = segment(" " .. label .. " ", "AvanteTitle")
  end
  local winbar = pill .. "%=" .. segment("", "AvanteSidebarWinHorizontalSeparator")
  if vim.api.nvim_win_is_valid(winid) then
    vim.api.nvim_set_option_value("winbar", winbar, { win = winid })
  end
end

function M.install()
  local Sidebar = require("avante.sidebar")
  if Sidebar._thiran_model_header then
    return
  end
  Sidebar._thiran_model_header = true
  local render_header = Sidebar.render_header
  function Sidebar:render_header(winid, bufnr, header_text, hl, reverse_hl, opts)
    local avante_config = require("avante.config")
    local provider = avante_config.provider
    local project_root = self.chat_history_project_root or ""

    local model, mode = live_choice(self)
    if model then
      M.remember(project_root, provider, model, mode)
    end
    render_header(self, winid, bufnr, header_text, hl, reverse_hl, opts)
    if model or not (opts and opts.include_model) then
      return
    end
    model, mode = M.current(project_root, provider)
    if model then
      show_cached(winid, provider, model, mode)
    end
  end
end

return M
