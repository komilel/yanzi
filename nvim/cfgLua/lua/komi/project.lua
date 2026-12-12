local M = {}

local web = { "package.json" }
local native = { "compile_commands.json", "compile_flags.txt", ".clangd", "CMakeLists.txt", "meson.build", "Makefile" }
local markers = {
  c = native,
  cpp = native,
  go = { "go.mod", "go.work" },
  rust = { "Cargo.toml" },
  zig = { "build.zig", "build.zig.zon" },
  python = { "pyproject.toml", "setup.py", ".venv", "venv", "requirements.txt" },
  javascript = web,
  javascriptreact = web,
  typescript = web,
  typescriptreact = web,
}

--- Look for the nearest marker, regardless of which name matched.
function M.nearest(bufnr, names)
  if vim.bo[bufnr].buftype ~= "" or vim.api.nvim_buf_get_name(bufnr) == "" then
    return nil
  end
  return vim.fs.root(bufnr, { names })
end

function M.root(bufnr)
  local names = markers[vim.bo[bufnr].filetype]
  return (names and M.nearest(bufnr, names)) or M.nearest(bufnr, { ".git" })
end

function M.pick(name)
  return require("telescope.builtin")[name]({ cwd = M.root(0) or vim.fn.getcwd() })
end

return M
