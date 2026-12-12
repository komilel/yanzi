local M = {}

function M.run(bufnr)
  local lint = require("lint")
  local names = lint.linters_by_ft[vim.bo[bufnr].filetype]
  if not names then
    return
  end

  vim.api.nvim_buf_call(bufnr, function()
    for _, name in ipairs(names) do
      local linter = assert(lint.linters[name], "Unknown linter: " .. name)
      if name == "eslint" then
        local project = require("komi.project")
        local root = project.nearest(bufnr, linter.required_files)
        if root then
          lint.try_lint(name, {
            cwd = root,
            wrap_linter = function(copy)
              local bin = vim.fs.find(function(dir, path)
                return dir == "node_modules" and vim.fn.executable(path .. "/node_modules/.bin/eslint") == 1
              end, { path = root, upward = true, type = "directory" })[1]
              if bin then
                copy.cmd = bin .. "/.bin/eslint"
              end
              return copy
            end,
          })
        end
      else
        -- Preserve NVF's working-directory and required-files behavior for other linters.
        if type(linter) == "function" then
          linter = linter()
        end
        local cwd = linter.cwd or vim.fn.getcwd()
        if
          not linter.required_files
          or vim.iter(linter.required_files):any(function(file)
            return vim.uv.fs_stat(vim.fs.joinpath(cwd, file)) ~= nil
          end)
        then
          linter.name = linter.name or name
          lint.lint(linter)
        end
      end
    end
  end)
end

return M
