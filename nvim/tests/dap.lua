-- Real launch / breakpoint / continue checks; fixtures are generated in isolated HOME.
local dap = require("dap")
dap.set_log_level("DEBUG")
local root = assert(vim.env.NVIM_AUDIT_TMP)
local errors = {}
local notify = vim.notify
vim.notify = function(message, level, opts)
  if level == vim.log.levels.ERROR then
    errors[#errors + 1] = tostring(message)
  end
  notify(message, level, opts)
end
vim.lsp.start = function()
  return nil
end

local function write(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(lines, path)
end
local function command(argv, cwd, timeout)
  local result = vim.system(argv, { cwd = cwd, text = true, timeout = timeout or 60000 }):wait()
  assert(result.code == 0, table.concat(argv, " ") .. "\n" .. (result.stderr or "") .. (result.stdout or ""))
end
local function mapping(lhs)
  return assert(vim.fn.maparg("<leader>" .. lhs, "n", false, true).callback, "Missing DAP map: " .. lhs)
end

local function launch_first(program)
  local select, input, confirm = vim.ui.select, vim.ui.input, vim.fn.confirm
  vim.ui.select = function(items, _, callback)
    callback(items[1], 1)
  end
  vim.fn.confirm = function(_, _, default)
    assert(default == 1, "Project build defaults to Run")
    return 2
  end
  vim.ui.input = function(_, callback)
    assert(program, "Unexpected launch prompt")
    callback(program)
  end
  mapping("dc")()
  return function()
    vim.ui.select, vim.ui.input, vim.fn.confirm = select, input, confirm
  end
end

local function exercise(label, path, line, start)
  errors = {}
  vim.cmd.edit(path)
  dap.clear_breakpoints()
  vim.api.nvim_win_set_cursor(0, { line, 0 })
  mapping("db")()
  local stopped = false
  local output = {}
  dap.listeners.after.event_output["integration"] = function(_, body)
    output[#output + 1] = body.output or ""
  end
  dap.listeners.after.event_stopped["integration"] = function(_, body)
    if body.reason == "breakpoint" then
      stopped = true
    end
  end
  local restore = start()
  local finished = vim.wait(120000, function()
    return stopped or #errors > 0
  end)
  if restore then
    restore()
  end
  assert(finished, label .. " never hit its breakpoint\n" .. table.concat(output))
  assert(stopped, label .. ": " .. table.concat(errors, "\n") .. "\n" .. table.concat(output))
  -- event_stopped starts asynchronous thread/stack loading; wait until the
  -- client has a focused frame before invoking Continue, just as the UI does.
  assert(
    vim.wait(10000, function()
      local session = dap.session()
      return session and session.stopped_thread_id and session.current_frame
    end),
    label .. " did not load a stopped stack frame"
  )
  local frame = dap.session().current_frame
  assert(frame.source and frame.source.path == path and frame.line == line, label .. ": " .. vim.inspect(frame))
  mapping("dc")()
  assert(
    vim.wait(15000, function()
      return next(dap.sessions()) == nil
    end),
    label .. " did not exit"
  )
  dap.listeners.after.event_stopped["integration"] = nil
  dap.listeners.after.event_output["integration"] = nil
  assert(#errors == 0, table.concat(errors, "\n"))
  print("PASS " .. label .. ": launch, hit breakpoint, continue, exit")
end

local function run()
  assert(vim.v.errmsg == "", vim.v.errmsg)
  vim.cmd.cd(root)
  write(root .. "/main.py", { "value = 42", "print(value)", "print('python done')" })
  exercise("Python/debugpy", root .. "/main.py", 2, launch_first)

  write(root .. "/main.js", { "const value = 42;", "console.log(value);", "console.log('node done');" })
  exercise("Node/js-debug", root .. "/main.js", 2, launch_first)

  local ts = root .. "/ts"
  write(ts .. "/package.json", { "{}" })
  write(ts .. "/src/main.ts", { "const value: number = 42;", "console.log(value);" })
  command({ "tsc", "--sourceMap", "--outDir", "dist", "src/main.ts" }, ts)
  exercise("TypeScript/js-debug (source map)", ts .. "/src/main.ts", 2, function()
    return launch_first("dist/main.js")
  end)

  local go = root .. "/go"
  write(go .. "/go.mod", { "module example.test/debug", "", "go 1.24" })
  write(
    go .. "/main.go",
    { "package main", 'import "fmt"', "func main() {", "  value := 42", "  fmt.Println(value)", "}" }
  )
  vim.env.GOPROXY, vim.env.GOSUMDB, vim.env.GOTOOLCHAIN = "off", "off", "local"
  vim.env.GOFLAGS = "-buildvcs=false" -- Scratch fixtures do not belong to an ancestor Git repo.
  exercise("Go/Delve", go .. "/main.go", 5, launch_first)
  write(go .. "/internal/sample/main_test.go", {
    "package sample",
    'import "testing"',
    "func TestValue(t *testing.T) {",
    "  value := 42",
    "  if value != 42 { t.Fatal(value) }",
    "}",
  })
  exercise("Go nearest test/Delve (nested package)", go .. "/internal/sample/main_test.go", 5, function()
    mapping("dt")()
  end)

  local c = root .. "/c project"
  write(
    c .. "/src/main.c",
    { "#include <stdio.h>", "int main(void) {", "  int value = 42;", '  printf("%d\\n", value);', "  return 0;", "}" }
  )
  exercise("C Build & Debug/CodeLLDB", c .. "/src/main.c", 4, launch_first)
  vim.fn.mkdir(c .. "/build", "p")
  write(c .. "/.nvim-dap-build.json", {
    vim.json.encode({ command = { "cc", "-g", "-O0", "src/main.c", "-o", "build/main" }, program = "build/main" }),
  })
  exercise("C project build/CodeLLDB (explicit command)", c .. "/src/main.c", 4, launch_first)

  local rust = root .. "/rust"
  vim.env.CARGO_NET_OFFLINE = "true"
  write(rust .. "/Cargo.toml", { "[package]", 'name = "debug-fixture"', 'version = "0.1.0"', 'edition = "2021"' })
  write(rust .. "/src/main.rs", { "fn main() {", "    let value = 42;", "    std::process::exit(value - 42);", "}" })
  exercise("Cargo Build & Debug/CodeLLDB", rust .. "/src/main.rs", 3, launch_first)

  local zig = root .. "/zig"
  write(zig .. "/src/main.zig", {
    'const std = @import("std");',
    "pub fn main() void {",
    "    var value: u8 = 41;",
    "    value += 1;",
    "    std.process.exit(value - 42);",
    "}",
  })
  exercise("Zig Build & Debug/CodeLLDB", zig .. "/src/main.zig", 4, launch_first)
  write(zig .. "/build.zig", {
    'const std = @import("std");',
    "pub fn build(b: *std.Build) void {",
    '    const exe = b.addExecutable(.{ .name = "fixture", .root_module = b.createModule(.{',
    '        .root_source_file = b.path("src/main.zig"), .target = b.graph.host, .optimize = .Debug,',
    "    }) });",
    "    b.installArtifact(exe);",
    "}",
  })
  -- Bootstrap Zig's build runner outside the debugger wait (expensive in a cold cache).
  command({ "zig", "build", "--help" }, zig, 360000)
  exercise("Zig project Build & Debug/CodeLLDB", zig .. "/src/main.zig", 4, launch_first)
  print("10 real DAP integration tests passed")
end

local ok, err = xpcall(run, debug.traceback)
if not ok then
  io.stderr:write(err .. "\n")
  dap.terminate({ all = true })
  vim.wait(3000, function()
    return next(dap.sessions()) == nil
  end)
  vim.cmd("cquit 1")
else
  vim.cmd("qa!")
end
