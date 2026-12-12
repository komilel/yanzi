local M = {}
local extensions = { bash = "sh", lua = "lua" }

local function active(buf)
  return vim.lsp.get_clients({ bufnr = buf, name = "otter-ls[" .. buf .. "]" })[1]
end

local function supported(buf)
  return vim.api.nvim_buf_is_loaded(buf)
    and vim.bo[buf].filetype == "nix"
    and vim.bo[buf].buftype == ""
    and vim.api.nvim_buf_line_count(buf) <= 4000
end

local function languages(buf, children, owned)
  local result = {}
  for _, lang in ipairs({ "bash", "lua" }) do
    if children[lang] then
      -- Otter can remove its sidecars on close even when configured not to write them.
      local path = vim.api.nvim_buf_get_name(buf) .. ".otter." .. extensions[lang]
      local in_use = vim.fn.bufnr(path)
      if not vim.uv.fs_lstat(path) and (in_use == -1 or (owned and owned[lang] == in_use)) then
        result[#result + 1] = lang
      end
    end
  end
  return result
end

local function activate(buf, langs)
  if #langs == 0 then
    return
  end
  vim.api.nvim_buf_call(buf, function()
    require("otter").activate(langs)
  end)
  local raft = require("otter.keeper").rafts[buf]
  if raft and raft.otterls.client_id then
    vim.b[buf].komi_otter_auto = { id = raft.otterls.client_id, buffers = raft.buffers }
  end
end

function M.refresh(buf)
  vim.schedule(function()
    if not supported(buf) then
      return
    end
    local current = active(buf)
    local auto = vim.b[buf].komi_otter_auto
    -- Keep manual activation/deactivation in charge once the user has intervened.
    if (current and (not auto or current.id ~= auto.id)) or (auto and not current) then
      return
    end
    local parser = vim.treesitter.get_parser(buf, "nix", { error = false })
    if not parser then
      return
    end
    parser:parse(true)
    local available = languages(buf, parser:children(), auto and auto.buffers)
    if not auto then
      activate(buf, available)
    elseif vim.iter(available):any(function(lang)
      return not auto.buffers[lang]
    end) then
      -- Don't refresh an active raft with a conflicting path; leave it alone.
      for lang in pairs(auto.buffers) do
        local path = vim.api.nvim_buf_get_name(buf) .. ".otter." .. extensions[lang]
        if vim.uv.fs_lstat(path) then
          return
        end
      end
      vim.api.nvim_buf_call(buf, require("otter").deactivate)
      -- Wait for the old client to exit, not merely detach, or Otter can reuse it.
      local function restart(attempts)
        if not supported(buf) or active(buf) then
          return
        end
        if vim.lsp.get_client_by_id(auto.id) then
          if attempts > 0 then
            vim.defer_fn(function()
              restart(attempts - 1)
            end, 25)
          end
          return
        end
        vim.b[buf].komi_otter_auto = nil
        activate(buf, languages(buf, parser:children()))
      end
      vim.schedule(function()
        restart(80)
      end)
    end
  end)
end

return M
