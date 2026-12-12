local project = require("komi.project")
local M = {}
local remembered = {}
local building = false
local process

-- FastAction can close without invoking on_choice. Keep the two build prompts cancellable.
local function select_target(items, options, on_choice)
  local lines = { options.prompt }
  for i, item in ipairs(items) do
    lines[#lines + 1] = ("%d. %s"):format(i, options.format_item(item))
  end
  local ok, index = pcall(vim.fn.inputlist, lines)
  on_choice(ok and items[index] or nil)
end

local function trust_project(spec)
  local lines = {
    "Run this project-supplied build?",
    "Directory: " .. spec.cwd,
    "Config: " .. spec.project_config,
    "Output: " .. spec.output,
    "Command (arguments as JSON): " .. vim.json.encode(spec.command),
  }
  local ok, choice = pcall(vim.fn.confirm, table.concat(lines, "\n"), "&Cancel\n&Run", 1, "Question")
  return ok and choice == 2
end

vim.api.nvim_create_autocmd("VimLeavePre", {
  group = vim.api.nvim_create_augroup("komi_build_debug", { clear = true }),
  callback = function()
    if process and not process:is_closing() then
      pcall(process.kill, process, "sigterm")
    end
  end,
})

local function path_from(dir, path)
  return vim.fs.normalize(vim.startswith(path, "/") and path or vim.fs.joinpath(dir, path), { expand_env = false })
end

local function scratch_dir()
  return assert(vim.uv.fs_mkdtemp(vim.fn.tempname() .. "-XXXXXX"))
end

local function project_plan(root)
  local config = vim.fs.joinpath(root, ".nvim-dap-build.json")
  local ok, spec = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(config), "\n"))
  end)
  if
    not ok
    or type(spec) ~= "table"
    or not vim.islist(spec.command)
    or #spec.command == 0
    or type(spec.program) ~= "string"
    or spec.program == ""
  then
    error(config .. ' must define a nonempty "command" argv array and a "program" path', 0)
  end
  for _, arg in ipairs(spec.command) do
    if type(arg) ~= "string" or arg:find("\0", 1, true) then
      error(config .. ": command arguments must be strings without NULs", 0)
    end
  end
  if spec.command[1] == "" then
    error(config .. ": missing command executable", 0)
  end
  if spec.program:find("\0", 1, true) then
    error(config .. ": program path must not contain NULs", 0)
  end
  return { cwd = root, command = spec.command, output = path_from(root, spec.program), project_config = config }
end

local function plan(buf)
  if vim.bo[buf].buftype ~= "" or vim.bo[buf].modified then
    error("Save the source buffer before Build & Debug", 0)
  end
  local file = vim.api.nvim_buf_get_name(buf)
  if file == "" or vim.fn.filereadable(file) ~= 1 then
    error("Build & Debug needs a saved source file", 0)
  end
  local override = project.nearest(buf, { ".nvim-dap-build.json" })
  if override then
    return project_plan(override)
  end
  local dir = vim.fs.dirname(file)
  local ft = vim.bo[buf].filetype
  if ft == "rust" then
    local root = project.nearest(buf, { "Cargo.toml" })
    if not root then
      error("No Cargo.toml found; use the manual launcher or .nvim-dap-build.json", 0)
    end
    return {
      cwd = root,
      command = { "cargo", "build", "--bins", "--message-format=json" },
      cargo = true,
    }
  end
  if ft == "zig" then
    local root = project.nearest(buf, { "build.zig" })
    local scratch = scratch_dir()
    if root then
      -- Use the project's default optimization mode and isolate this run's artifacts.
      return { cwd = root, command = { "zig", "build", "--prefix", scratch }, bin_dir = scratch .. "/bin" }
    end
    local out = scratch .. "/debuggee"
    return { cwd = dir, command = { "zig", "build-exe", "-ODebug", file, "-femit-bin=" .. out }, output = out }
  end
  if vim.endswith(file, ".h") or vim.endswith(file, ".hpp") or not vim.tbl_contains({ "c", "cpp" }, ft) then
    error("Open a C/C++ source file or configure a project target in .nvim-dap-build.json", 0)
  end
  local build_files =
    { "CMakeLists.txt", "meson.build", "Makefile", "makefile", "GNUmakefile", "compile_commands.json" }
  if project.nearest(buf, build_files) then
    error("This looks like a C/C++ project. Set its build command and target in .nvim-dap-build.json", 0)
  end
  local out = scratch_dir() .. "/debuggee"
  return { cwd = dir, command = { ft == "c" and "cc" or "c++", "-g", "-O0", file, "-o", out }, output = out }
end

local function cargo_outputs(stdout)
  local found, diagnostics = {}, {}
  for line in vim.gsplit(stdout or "", "\n", { plain = true, trimempty = true }) do
    local ok, item = pcall(vim.json.decode, line)
    if ok and type(item) == "table" then
      if
        item.reason == "compiler-artifact"
        and type(item.executable) == "string"
        and type(item.target) == "table"
        and type(item.target.name) == "string"
        and type(item.target.kind) == "table"
        and vim.tbl_contains(item.target.kind, "bin")
      then
        found[item.executable] = item.target.name
      elseif item.reason == "compiler-message" and item.message and item.message.rendered then
        diagnostics[#diagnostics + 1] = item.message.rendered
      end
    end
  end
  return found, table.concat(diagnostics, "\n")
end

local function outputs(spec, cargo)
  if spec.output then
    return { [spec.output] = vim.fs.basename(spec.output) }
  elseif spec.bin_dir then
    local found = {}
    if vim.fn.isdirectory(spec.bin_dir) == 1 then
      for file in vim.fs.dir(spec.bin_dir) do
        found[vim.fs.joinpath(spec.bin_dir, file)] = file
      end
    end
    return found
  end
  return cargo
end

local function build_failure(spec, message)
  local lines = vim.split(message, "\n", { plain = true, trimempty = true })
  -- Resolve compiler paths relative to the build, not whatever window is active now.
  local parsed = vim.fn.getqflist({ lines = lines, efm = vim.o.errorformat }).items
  for _, item in ipairs(parsed) do
    if item.bufnr > 0 then
      local name = vim.fn.bufname(item.bufnr)
      if name ~= "" and not vim.startswith(name, "/") then
        item.bufnr = vim.fn.bufadd(path_from(spec.cwd, name))
      end
    end
  end
  vim.fn.setqflist({}, " ", { title = "Build & Debug: " .. spec.command[1], items = parsed })
  vim.notify("Build & Debug failed; see :copen\n" .. (lines[#lines] or "No build output"), vim.log.levels.ERROR)
end

local function program(spec, ft)
  return coroutine.create(function(waiting)
    local abort = require("dap").ABORT
    if building then
      vim.notify("A debug build is already in progress", vim.log.levels.WARN)
      vim.schedule(function()
        coroutine.resume(waiting, abort)
      end)
      return
    end
    building = true
    local function finish(value)
      building = false
      vim.schedule(function()
        coroutine.resume(waiting, value or abort)
      end)
    end
    local function on_exit(result)
      process = nil
      local cargo, messages = {}, ""
      if spec.cargo then
        cargo, messages = cargo_outputs(result.stdout)
      end
      if result.code ~= 0 or (result.signal or 0) ~= 0 then
        local status = (result.signal or 0) > 0 and ("Build terminated by signal " .. result.signal) or ""
        build_failure(
          spec,
          table.concat({ status, result.stderr or "", spec.cargo and messages or result.stdout or "" }, "\n")
        )
        finish()
        return
      end
      local found = outputs(spec, cargo)
      local items = {}
      for path, label in pairs(found) do
        local stat = vim.uv.fs_stat(path)
        if stat and stat.type == "file" and vim.fn.executable(path) == 1 then
          items[#items + 1] = { path = path, label = label }
        end
      end
      table.sort(items, function(a, b)
        return a.path < b.path
      end)
      local key = ft .. ":" .. spec.cwd
      local function pick(item)
        if item then
          remembered[key] = item.label
        end
        finish(item and item.path)
      end
      if #items == 0 then
        build_failure(spec, "Build succeeded but produced no executable to debug")
        finish()
      elseif #items == 1 then
        pick(items[1])
      else
        local matches = vim.tbl_filter(function(item)
          return item.label == remembered[key]
        end, items)
        if #matches == 1 then
          pick(matches[1])
        else
          select_target(items, {
            prompt = "Debug target (remembered for this session):",
            format_item = function(item)
              return item.label .. " — " .. item.path
            end,
          }, pick)
        end
      end
    end
    local function run()
      vim.notify("Building with " .. spec.command[1] .. "…")
      local ok, err = pcall(vim.system, spec.command, { cwd = spec.cwd, text = true }, vim.schedule_wrap(on_exit))
      if ok then
        process = err
      else
        build_failure(spec, tostring(err))
        finish()
      end
    end
    if spec.project_config and not trust_project(spec) then
      finish()
    else
      run()
    end
  end)
end

function M.configuration(kind)
  return setmetatable({ name = kind .. ": Build & Debug", type = "codelldb", request = "launch" }, {
    __call = function(config)
      local buf = vim.api.nvim_get_current_buf()
      local ok, spec = pcall(plan, buf)
      if not ok then
        vim.notify(tostring(spec), vim.log.levels.WARN)
        return { name = config.name, type = config.type, request = config.request, program = require("dap").ABORT }
      end
      return {
        name = config.name,
        type = config.type,
        request = config.request,
        program = program(spec, vim.bo[buf].filetype),
        cwd = spec.cwd,
      }
    end,
  })
end

return M
