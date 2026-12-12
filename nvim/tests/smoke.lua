-- Run with tests/smoke.sh against the built configuration, not `nvim --clean`.
-- Only targeted LSP tests start servers; all files and state are isolated.
local function run()
  assert(vim.v.errmsg == "", "startup error: " .. vim.v.errmsg)
  local start_lsp = vim.lsp.start
  local function skip_lsp()
    return nil
  end
  vim.lsp.start = skip_lsp
  local root = assert(vim.env.NVIM_AUDIT_TMP)
  vim.cmd.cd(root)
  local passed = 0
  local function test(name, fn)
    fn()
    passed = passed + 1
    print("PASS " .. name)
  end
  local function mapping(lhs, mode)
    return vim.fn.maparg(lhs, mode or "n", false, true)
  end
  local function load_plugin(name)
    require("lz.n").trigger_load(name)
    assert(vim.v.errmsg == "", vim.v.errmsg)
  end
  local function keys(sequence)
    vim.api.nvim_feedkeys(vim.keycode(sequence), "mx", false)
  end

  test("format and toggle mappings are distinct, global, and survive LSP attach", function()
    local format = mapping("<leader>lf").callback
    local toggle = mapping("<leader>ltf").callback
    assert(type(format) == "function" and type(toggle) == "function" and format ~= toggle)
    assert(type(mapping("<leader>lf", "x").callback) == "function")
    default_on_attach({}, vim.api.nvim_get_current_buf())
    assert(mapping("<leader>lf").callback == format)
    assert(mapping("<leader>ltf").callback == toggle)
    assert(mapping("]d").buffer == 0 and mapping("[d").buffer == 0)
    toggle()
    assert(vim.b.disableFormatSave == true)
    toggle()
    assert(vim.b.disableFormatSave == false)
  end)

  test("diagnostics use jump and do not shadow DAP stack mappings", function()
    local jump, count = vim.diagnostic.jump, nil
    vim.diagnostic.jump = function(opts)
      count = opts.count
    end
    mapping("]d").callback()
    assert(count == 1)
    mapping("[d").callback()
    assert(count == -1)
    vim.diagnostic.jump = jump
    assert(type(vim.diagnostic.config().jump.on_jump) == "function")
    assert(next(mapping("<leader>dv")) == nil)
    assert(type(mapping("<leader>ud").callback) == "function")
  end)

  test("Conform has one save hook and manual formatting works without an LSP", function()
    load_plugin("conform-nvim")
    local hooks = vim.api.nvim_get_autocmds({ group = "Conform" })
    local pre, post = 0, 0
    for _, hook in ipairs(hooks) do
      if hook.event == "BufWritePre" then
        pre = pre + 1
      end
      if hook.event == "BufWritePost" then
        post = post + 1
      end
    end
    assert(pre == 1 and post == 0, vim.inspect(hooks))
    vim.cmd.edit(root .. "/format.lua")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "local x={a=1}", "return x" })
    mapping("<leader>lf").callback()
    assert(vim.api.nvim_buf_get_lines(0, 0, 1, false)[1] == "local x = { a = 1 }")
    local completed = false
    local attempted = require("conform").format({
      async = false,
      range = { start = { 1, 0 }, ["end"] = { 1, 10 } },
    }, function(err)
      assert(not err, err)
      completed = true
    end)
    assert(attempted and completed)
    vim.b.disableFormatSave = true
    vim.api.nvim_buf_set_lines(0, 0, 1, false, { "local x={a=2}" })
    vim.cmd("write")
    assert(vim.fn.readfile(root .. "/format.lua")[1] == "local x={a=2}")
    vim.b.disableFormatSave = false
    vim.cmd("write")
    assert(vim.fn.readfile(root .. "/format.lua")[1] == "local x = { a = 2 }")
    assert(not vim.bo.modified)
  end)

  test("language parsers and JSX/TSX tooling are available", function()
    for _, tool in ipairs({ "go", "cargo", "rustc", "rustfmt", "zig" }) do
      assert(vim.fn.executable(tool) == 1, "missing tool: " .. tool)
    end
    for _, lang in ipairs({
      "c",
      "cpp",
      "zig",
      "nix",
      "lua",
      "markdown",
      "markdown_inline",
      "typescript",
      "tsx",
      "python",
      "rust",
      "go",
    }) do
      assert(vim.treesitter.language.add(lang), "missing parser: " .. lang)
    end
    local filetypes = vim.lsp.config["typescript-language-server"].filetypes
    local conform = require("conform")
    local linters = require("lint").linters_by_ft
    for _, ft in ipairs({ "javascript", "typescript", "javascriptreact", "typescriptreact" }) do
      assert(vim.tbl_contains(filetypes, ft), "missing LSP filetype: " .. ft)
      assert(vim.deep_equal(conform.formatters_by_ft[ft], { "prettier" }))
      assert(vim.deep_equal(linters[ft], { "eslint" }))
    end
  end)

  test("ESLint uses the nearest config for the saved buffer, not the editor cwd", function()
    local lint = require("lint")
    local workspace = root .. "/web"
    local app = workspace .. "/apps/site"
    vim.fn.mkdir(app .. "/src", "p")
    vim.fn.writefile({}, workspace .. "/eslint.config.js")
    vim.fn.writefile({}, app .. "/eslint.config.cjs")
    local cwd = vim.fn.getcwd()
    vim.cmd.cd(workspace)
    local current = vim.api.nvim_get_current_buf()
    local original, calls = lint.lint, {}
    lint.lint = function(linter, opts)
      calls[#calls + 1] = { linter = linter, cwd = opts and opts.cwd, buf = vim.api.nvim_get_current_buf() }
    end
    local function run(path, ft)
      local buf = path and vim.fn.bufadd(path) or vim.api.nvim_create_buf(false, true)
      vim.bo[buf].filetype = ft
      nvf_lint(buf)
      assert(vim.api.nvim_get_current_buf() == current and vim.fn.getcwd() == workspace)
      return buf
    end
    local eslint = lint.linters.eslint
    assert(vim.fn.executable(eslint.cmd) == 1 and eslint.stdin)
    local local_eslint = workspace .. "/node_modules/.bin/eslint"
    vim.fn.mkdir(vim.fs.dirname(local_eslint), "p")
    vim.fn.writefile({ "#!/bin/sh", "exit 0" }, local_eslint)
    assert(vim.uv.fs_chmod(local_eslint, 448))
    local configured = run(app .. "/src/App.tsx", "typescriptreact")
    local parent = run(workspace .. "/index.js", "javascript")
    run(root .. "/unconfigured.ts", "typescript")
    run(nil, "javascriptreact")
    local shell = run(root .. "/script.sh", "sh")
    assert(#calls == 3, vim.inspect(calls))
    assert(calls[1].linter.name == "eslint" and calls[1].cwd == app and calls[1].buf == configured)
    assert(calls[2].linter.name == "eslint" and calls[2].cwd == workspace and calls[2].buf == parent)
    assert(calls[1].linter.cmd == local_eslint and calls[2].linter.cmd == local_eslint)
    assert(calls[3].linter.name == "shellcheck" and calls[3].buf == shell)
    assert(eslint.cwd == nil and eslint.cmd ~= local_eslint)
    assert(vim.fn.delete(local_eslint) == 0)
    lint.lint = original
    vim.cmd.cd(cwd)

    vim.fn.writefile(
      { 'module.exports = [{ files: ["**/*.jsx"], rules: { "no-debugger": "error" } }];' },
      app .. "/eslint.config.cjs"
    )
    local file = app .. "/src/sample.jsx"
    vim.fn.writefile({ "debugger;" }, file)
    vim.cmd.edit(file)
    local buf = vim.api.nvim_get_current_buf()
    local ns = lint.get_namespace("eslint")
    nvf_lint(buf)
    local diagnostics
    assert(
      vim.wait(10000, function()
        diagnostics = vim.diagnostic.get(buf, { namespace = ns })
        return #diagnostics > 0
      end),
      "ESLint did not publish diagnostics"
    )
    assert(diagnostics[1].code == "no-debugger" and vim.fn.getcwd() == cwd, vim.inspect(diagnostics))
  end)

  test("clangd attaches from a subproject and Conform uses clang-format", function()
    local repo = root .. "/clang"
    local app = repo .. "/app"
    vim.fn.mkdir(repo .. "/.git", "p")
    vim.fn.mkdir(app .. "/src", "p")
    vim.fn.writefile({ "-std=c17" }, app .. "/compile_flags.txt")
    vim.fn.writefile({ "BasedOnStyle: LLVM" }, app .. "/.clang-format")
    local file = app .. "/src/main.c"
    vim.fn.writefile({ "int main(void){return 0;}" }, file)
    vim.lsp.start = start_lsp
    vim.cmd.edit(file)
    local client
    assert(
      vim.wait(10000, function()
        client = vim.lsp.get_clients({ bufnr = 0, name = "clangd" })[1]
        return client ~= nil
      end),
      "clangd did not attach; check " .. vim.lsp.log.get_filename()
    )
    assert(client.root_dir == app, vim.inspect(client.root_dir))
    assert(type(mapping("<leader>la", "n").callback) == "function")
    local visual = mapping("<leader>la", "x")
    assert(visual.buffer == 1 and visual.callback == vim.lsp.buf.code_action)
    local conform = require("conform")
    assert(vim.deep_equal(conform.formatters_by_ft.c, { "clang-format" }))
    assert(conform.get_formatter_info("clang-format", 0).available)
    mapping("<leader>lf").callback()
    assert(vim.api.nvim_get_current_line() == "int main(void) { return 0; }")
    client:stop()
    vim.lsp.start = skip_lsp
    vim.cmd("hide enew")
  end)

  test("visual indentation keeps the selection active across repeated edits", function()
    vim.cmd.enew()
    vim.bo.expandtab = true
    vim.bo.shiftwidth = 2
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "one", "two" })
    keys("ggVj>>")
    assert(vim.fn.mode() == "V")
    assert(vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), { "    one", "    two" }))
    keys("<<")
    assert(vim.fn.mode() == "V")
    assert(vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), { "one", "two" }))
    keys("<Esc>")
    vim.cmd("hide enew")
  end)

  test("Marksman attaches even when the session overrides its .NET runtime", function()
    local project = root .. "/markdown"
    -- NVF prioritizes .git over .marksman.toml. Never let it index an ancestor of the fixture.
    vim.fn.mkdir(project .. "/.git", "p")
    local dotnet_root, dotnet_root_x64 = vim.env.DOTNET_ROOT, vim.env.DOTNET_ROOT_X64
    local wrong_runtime = root .. "/wrong-dotnet-runtime"
    vim.env.DOTNET_ROOT, vim.env.DOTNET_ROOT_X64 = wrong_runtime, wrong_runtime
    vim.lsp.start = start_lsp
    for _, name in ipairs({ "README.md", "Notes.md" }) do
      local path = project .. "/" .. name
      vim.fn.writefile({ "# Markdown" }, path)
      vim.cmd.edit(path)
      local bufnr = vim.api.nvim_get_current_buf()
      assert(
        vim.wait(25000, function()
          return #vim.lsp.get_clients({ bufnr = bufnr, name = "marksman" }) == 1
        end),
        "Marksman did not attach to " .. name .. "; check " .. vim.lsp.log.get_filename()
      )
    end
    assert(vim.env.DOTNET_ROOT == wrong_runtime and vim.env.DOTNET_ROOT_X64 == wrong_runtime)
    vim.env.DOTNET_ROOT, vim.env.DOTNET_ROOT_X64 = dotnet_root, dotnet_root_x64
    vim.lsp.start = skip_lsp
  end)

  test("Nix injects Lua and Bash and automatically attaches Otter once", function()
    local dir = root .. "/embedded"
    vim.fn.mkdir(dir .. "/.git", "p")
    local lines = {
      "{",
      "  lua = lib.generators.mkLuaInline ''",
      "    vim.opt.number = true",
      "  '';",
      "  postInstall = ''",
      "    printf 'hello\\n'",
      "  '';",
      "}",
    }
    vim.fn.writefile({ "{ x = 1; }" }, dir .. "/plain.nix")
    vim.fn.writefile(vim.list_slice(lines, 5, 8), dir .. "/existing.nix")
    vim.fn.writefile({ "keep me" }, dir .. "/existing.nix.otter.sh")
    vim.fn.writefile({ lines[1], unpack(vim.list_slice(lines, 5, 8)) }, dir .. "/embedded.nix")
    vim.lsp.start = function(config, ...)
      if config.name ~= "nixd" then
        return start_lsp(config, ...)
      end
    end
    vim.cmd.edit(dir .. "/plain.nix")
    local plain = vim.api.nvim_get_current_buf()
    vim.cmd.edit(dir .. "/existing.nix")
    local existing = vim.api.nvim_get_current_buf()
    vim.api.nvim_buf_set_lines(existing, 0, 0, false, { lines[1] })
    vim.cmd("silent write")
    vim.wait(100, function()
      return false
    end)
    assert(#vim.lsp.get_clients({ bufnr = existing }) == 0)
    vim.cmd.bwipeout(existing)
    assert(vim.fn.readfile(dir .. "/existing.nix.otter.sh")[1] == "keep me")
    vim.cmd.edit(dir .. "/embedded.nix")
    local buf = vim.api.nvim_get_current_buf()
    local function otter_clients()
      return vim.lsp.get_clients({ bufnr = buf, name = "otter-ls[" .. buf .. "]" })
    end
    assert(vim.wait(10000, function()
      return #otter_clients() == 1 and #vim.lsp.get_clients({ name = "bash-language-server" }) > 0
    end))
    local bash_id = otter_clients()[1].id
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.cmd("silent write")
    assert(
      vim.wait(20000, function()
        return #otter_clients() == 1
          and otter_clients()[1].id ~= bash_id
          and #vim.lsp.get_clients({ name = "lua-language-server" }) > 0
      end),
      "Embedded Lua/Bash did not attach; check " .. vim.lsp.log.get_filename()
    )
    assert(#vim.lsp.get_clients({ bufnr = plain }) == 0)
    local parser = vim.treesitter.get_parser(buf, "nix")
    parser:parse(true)
    assert(parser:children().lua and parser:children().bash)
    local id = otter_clients()[1].id
    vim.api.nvim_exec_autocmds("BufWritePost", { group = "komi_editor", buffer = buf })
    vim.wait(100, function()
      return false
    end)
    assert(#otter_clients() == 1 and otter_clients()[1].id == id)
    local late = dir .. "/embedded.nix.otter.lua"
    assert(vim.fn.filereadable(late) == 0)
    vim.fn.writefile({ "also keep me" }, late)
    vim.cmd.bwipeout(buf)
    assert(vim.fn.readfile(late)[1] == "also keep me")
    vim.lsp.start = skip_lsp
  end)

  test("concatenated Nix hooks inject Bash and get Otter completion", function()
    local dir = root .. "/appended-hooks"
    vim.fn.mkdir(dir .. "/.git", "p")
    local file = dir .. "/package.nix"
    local lines = {
      "previous: {",
      "  preCheck = (previous.preCheck or \"\") + ''",
      [[    export GST_PLUGIN_PATH="${deps}/lib''${GST_PLUGIN_PATH:+:$GST_PLUGIN_PATH}"]],
      "    expo",
      "  '';",
      "  postPatch = (previous.postPatch or \"\") + ''",
      "    rm -f generated.js",
      "  '';",
      '  postInstall = (previous.postInstall or "") + "install main $out";',
      '  note = (previous.note or "") + "ordinary text";',
      "}",
    }
    vim.fn.writefile(lines, file)
    vim.lsp.start = function(config, ...)
      if config.name ~= "nixd" then
        return start_lsp(config, ...)
      end
    end
    vim.cmd.edit(file)
    local buf = vim.api.nvim_get_current_buf()
    local parser = vim.treesitter.get_parser(buf, "nix")
    parser:parse(true)
    local function language_at(line, text)
      local col = assert(lines[line]:find(text, 1, true)) - 1
      return parser:language_for_range({ line - 1, col, line - 1, col + #text }):lang()
    end
    assert(language_at(3, "export") == "bash")
    assert(language_at(3, "deps") == "nix")
    assert(language_at(4, "expo") == "bash")
    assert(language_at(7, "rm") == "bash")
    assert(language_at(9, "install main") == "bash")
    assert(language_at(10, "ordinary text") == "nix")
    local otter
    assert(
      vim.wait(15000, function()
        otter = vim.lsp.get_clients({ bufnr = buf, name = "otter-ls[" .. buf .. "]" })[1]
        local state = vim.b[buf].komi_otter_auto
        return otter
          and state
          and #vim.lsp.get_clients({ bufnr = state.buffers.bash, name = "bash-language-server" }) == 1
      end),
      "Bash server did not attach to the virtual buffer"
    )
    local pending, items, completion_error = false, {}, nil
    assert(
      vim.wait(10000, function()
        if vim.iter(items):any(function(item)
          return item.label == "export"
        end) then
          return true
        end
        if not pending and not completion_error then
          -- The Bash server indexes the new virtual document asynchronously.
          pending = true
          otter:request("textDocument/completion", {
            textDocument = { uri = vim.uri_from_bufnr(buf) },
            position = { line = 3, character = #lines[4] },
          }, function(err, result)
            pending, items, completion_error = false, result and (result.items or result) or {}, err
          end, buf)
        end
        return false
      end, 150),
      "No export completion from Otter: " .. vim.inspect({ error = completion_error, items = items })
    )
    vim.cmd.bwipeout(buf)
    vim.lsp.start = skip_lsp
  end)

  test("inlay hints initialize once and manual toggling is buffer-local", function()
    local a = vim.api.nvim_get_current_buf()
    local b = vim.api.nvim_create_buf(false, true)
    local original = vim.lsp.get_client_by_id
    vim.lsp.get_client_by_id = function()
      return {
        supports_method = function()
          return true
        end,
      }
    end
    local function attach()
      vim.api.nvim_exec_autocmds("LspAttach", {
        group = "komi_editor",
        buffer = a,
        data = { client_id = 999 },
      })
    end
    vim.b[a].komi_inlay_hints_initialized = nil
    vim.lsp.inlay_hint.enable(false, { bufnr = a })
    vim.lsp.inlay_hint.enable(true, { bufnr = b })
    attach()
    assert(vim.lsp.inlay_hint.is_enabled({ bufnr = a }))
    mapping("<leader>li").callback()
    attach()
    assert(not vim.lsp.inlay_hint.is_enabled({ bufnr = a }))
    assert(vim.lsp.inlay_hint.is_enabled({ bufnr = b }))
    vim.lsp.get_client_by_id = original
  end)

  test("lsp-overloads v2 registers its handler before any client attaches", function()
    local hooks = vim.api.nvim_get_autocmds({ group = "LspOverloadsAttach", event = "LspAttach" })
    assert(#hooks == 1)
    assert(require("lsp-overloads._core.configuration").current.display_automatically)
  end)

  test("search commands are available before first keypress", function()
    assert(vim.fn.exists(":Telescope") == 2)
    vim.cmd("Telescope keymaps")
    require("telescope.actions").close(vim.api.nvim_get_current_buf())
    assert(vim.fn.executable("fd") == 1 and vim.fn.executable("rg") == 1)
    local pickers = require("telescope.config").pickers
    assert(pickers.find_files.hidden)
    assert(vim.tbl_contains(pickers.find_files.find_command, ".git"))
    assert(vim.tbl_contains(pickers.live_grep.additional_args, "--hidden"))
  end)

  test("Telescope project keys use the buffer root without changing cwd", function()
    local repo = root .. "/search"
    local app = repo .. "/packages/app"
    vim.fn.mkdir(repo .. "/.git", "p")
    vim.fn.mkdir(app, "p")
    vim.fn.writefile({ "{}" }, app .. "/package.json")
    local telescope = require("telescope.builtin")
    local cwd = vim.fn.getcwd()
    local pickers = { sf = "find_files", sg = "live_grep", sw = "grep_string" }
    local originals = {}
    local picked, used_root
    for _, picker in pairs(pickers) do
      originals[picker] = telescope[picker]
      telescope[picker] = function(opts)
        picked, used_root = picker, opts.cwd
      end
    end
    local function pick(lhs)
      mapping("<leader>" .. lhs).callback()
      -- lz.n's first-use callback re-feeds the real mapping.
      vim.api.nvim_feedkeys("", "x", false)
    end
    vim.cmd.edit(app .. "/main.ts")
    for lhs, picker in pairs(pickers) do
      pick(lhs)
      assert(picked == picker and used_root == app and vim.fn.getcwd() == cwd, vim.inspect({ picked, used_root }))
    end
    vim.cmd.edit(repo .. "/README.md")
    pick("sf")
    assert(used_root == repo)
    vim.cmd.enew()
    pick("sg")
    assert(used_root == cwd and vim.fn.getcwd() == cwd)
    for picker, original in pairs(originals) do
      telescope[picker] = original
    end
  end)

  test("AI plugins load without reading tokens or starting a conversation", function()
    assert(vim.fn.exists(":CodeCompanionChat") == 2)
    assert(vim.fn.exists(":ClaudeCode") == 2)
    load_plugin("codecompanion.nvim")
    local config = require("codecompanion.config")
    assert(config.interactions.chat.opts.completion_provider == "blink")
    assert(config.display.chat.opts == nil)
    assert(Snacks.config.picker.ui_select == false)
    assert(vim.ui.select == require("fastaction").select)
  end)

  test("DAP adapters and launch/attach configurations are installed", function()
    local dap = require("dap")
    for _, ft in ipairs({
      "c",
      "cpp",
      "python",
      "go",
      "rust",
      "zig",
      "javascript",
      "typescript",
      "javascriptreact",
      "typescriptreact",
    }) do
      assert(#dap.configurations[ft] >= 2, "missing configurations for " .. ft)
      for _, config in ipairs(dap.configurations[ft]) do
        assert(dap.adapters[config.type], "missing adapter: " .. config.type)
      end
    end
    for _, name in ipairs({ "pwa-node", "codelldb" }) do
      local adapter = dap.adapters[name]
      assert(vim.fn.executable(adapter.command or adapter.executable.command) == 1)
    end
    dap.adapters.debugpy(function(adapter)
      assert(vim.fn.executable(adapter.command) == 1)
    end, { request = "launch" })
    local vscode_config = { type = "node" }
    dap.adapters.node(function(adapter)
      assert(adapter.type == "server")
    end, vscode_config)
    assert(vscode_config.type == "pwa-node")
    assert(type(require("dap-go").debug_test) == "function")
    assert(mapping("<leader>db").callback == dap.toggle_breakpoint)
    assert(mapping("<leader>dc").callback == dap.continue)
    assert(type(mapping("<leader>dB").callback) == "function")
    assert(type(mapping("<leader>dl").callback) == "function")
  end)

  local function resolve_prompt(thread, value)
    local original_input = vim.ui.input
    vim.ui.input = function(_, callback)
      callback(value)
    end
    local done, result = false, nil
    local co = coroutine.create(function()
      result = coroutine.yield()
      done = true
    end)
    assert(coroutine.resume(co))
    assert(coroutine.resume(thread, co))
    assert(
      vim.wait(1000, function()
        return done
      end),
      "prompt never completed"
    )
    vim.ui.input = original_input
    return result
  end

  test("DAP roots, virtualenv selection and cancellation are predictable", function()
    local helper, dap = require("komi.dap"), require("dap")
    local project = root .. "/app"
    vim.fn.mkdir(project .. "/src", "p")
    vim.fn.writefile({ "{}" }, project .. "/package.json")
    vim.cmd.edit(project .. "/src/Test.ts")
    assert(helper.root() == project)
    assert(resolve_prompt(dap.configurations.typescript[1].program(), nil) == dap.ABORT)
    assert(resolve_prompt(dap.configurations.typescript[1].program(), "missing.js") == dap.ABORT)
    vim.fn.writefile({ "console.log(42)" }, project .. "/main.mjs")
    assert(resolve_prompt(dap.configurations.typescript[1].program(), "main.mjs") == project .. "/main.mjs")
    assert(resolve_prompt(dap.configurations.javascript[2].port(), "70000") == dap.ABORT)
    assert(resolve_prompt(dap.configurations.javascript[2].port(), "9229") == 9229)
    vim.fn.writefile({}, project .. "/pyproject.toml")
    vim.fn.mkdir(project .. "/.venv/bin", "p")
    vim.fn.writefile({ "#!/bin/sh", "exit 0" }, project .. "/.venv/bin/python")
    assert(vim.uv.fs_chmod(project .. "/.venv/bin/python", 448))
    vim.cmd.edit(project .. "/src/Test.py")
    local venv = vim.env.VIRTUAL_ENV
    vim.env.VIRTUAL_ENV = nil
    assert(helper.root() == project)
    assert(helper.python_path() == project .. "/.venv/bin/python")
    vim.env.VIRTUAL_ENV = project .. "/.venv"
    assert(helper.python_path() == project .. "/.venv/bin/python")
    vim.env.VIRTUAL_ENV = venv
  end)

  test("Build & Debug aborts an unconfirmed or failed build without launching a stale target", function()
    local dap = require("dap")
    local dir = root .. "/debug-failure"
    vim.fn.mkdir(dir, "p")
    vim.fn.writefile({ "int main(void) { return 0; }" }, dir .. "/main.c")
    vim.fn.writefile({ "#!/bin/sh", "exit 0" }, dir .. "/stale")
    assert(vim.uv.fs_chmod(dir .. "/stale", 448))
    vim.fn.writefile({ vim.json.encode({ command = { "false" }, program = "stale" }) }, dir .. "/.nvim-dap-build.json")
    vim.cmd.edit(dir .. "/main.c")
    local config = dap.configurations.c[1]
    local system, confirm, notify = vim.system, vim.fn.confirm, vim.notify
    local calls = 0
    vim.system = function(...)
      calls = calls + 1
      return system(...)
    end
    vim.notify = function() end
    assert(vim.fn.getqflist({ title = 0 }).title ~= "Build & Debug: false")
    vim.fn.confirm = function(message, _, default)
      assert(default == 1 and message:find('"false"', 1, true) and message:find("stale", 1, true))
      return 0
    end
    assert(resolve_prompt(config().program, nil) == dap.ABORT)
    assert(calls == 0)
    vim.fn.confirm = function()
      return 2
    end
    assert(resolve_prompt(config().program, nil) == dap.ABORT)
    assert(calls == 1 and vim.fn.getqflist({ title = 0 }).title == "Build & Debug: false")
    vim.system = function(_, _, callback)
      callback({ code = 0, signal = 15 })
    end
    assert(resolve_prompt(config().program, nil) == dap.ABORT)
    vim.bo.modified = true
    assert(config().program == dap.ABORT)
    vim.bo.modified = false
    vim.system, vim.fn.confirm, vim.notify = system, confirm, notify
  end)

  test("PlantUML renders unsaved buffers and local includes as text/PNG/SVG", function()
    assert(vim.fn.exists(":PlantumlPreview") == 2)
    assert(vim.fn.exists(":PlantumlExport") == 2)
    assert(vim.fn.exists(":PlantumlStartDocker") == 0)
    local dir = root .. "/diagrams with spaces"
    vim.fn.mkdir(dir, "p")
    vim.fn.writefile({ "participant Alice" }, dir .. "/actors.puml")
    vim.cmd.edit(dir .. "/test.puml")
    assert(vim.bo.filetype == "plantuml")
    vim.api.nvim_buf_set_lines(
      0,
      0,
      -1,
      false,
      { "@startuml", "!include actors.puml", "Alice -> Bob: unsaved", "@enduml" }
    )
    local puml = require("komi.plantuml")
    local function render(format)
      local done, error, output = false, nil, nil
      puml.render(0, format, function(err, data)
        error, output, done = err, data, true
      end)
      assert(
        vim.wait(40000, function()
          return done
        end),
        "renderer timed out"
      )
      return error, output
    end
    local err, text = render("ascii")
    assert(not err, err)
    assert(text:find("Alice", 1, true) and text:find("unsaved", 1, true))
    local png_err, png = render("png")
    assert(not png_err, png_err)
    assert(png:sub(1, 8) == "\137PNG\r\n\26\n", "invalid PNG header")
    local svg_err, svg = render("svg")
    assert(not svg_err, svg_err)
    assert(svg:find("<svg", 1, true))
    local svgpath = dir .. "/export with spaces.svg"
    vim.cmd("PlantumlExport svg " .. svgpath)
    assert(vim.wait(40000, function()
      return vim.fn.filereadable(svgpath) == 1
    end))
    assert(table.concat(vim.fn.readfile(svgpath)):find("<svg", 1, true))
    vim.fn.writefile({ "do not overwrite" }, svgpath)
    vim.cmd("PlantumlExport svg " .. svgpath)
    assert(vim.fn.readfile(svgpath)[1] == "do not overwrite")
    -- ALLOWLIST blocks URL includes rather than fetching them during local render.
    vim.api.nvim_buf_set_lines(
      0,
      0,
      -1,
      false,
      { "@startuml", "!includeurl http://127.0.0.1:9/blocked.puml", "@enduml" }
    )
    assert(render("svg") ~= nil, "remote include was not rejected")
  end)

  test("PlantUML ignores replaced jobs, guards source exports and only opens local files", function()
    local puml = require("komi.plantuml")
    local system, notify = vim.system, vim.notify
    local calls, callbacks, killed, stale = {}, {}, 0, false
    vim.notify = function() end
    vim.system = function(cmd, opts, callback)
      calls[#calls + 1] = { cmd = cmd, opts = opts }
      callbacks[#callbacks + 1] = callback
      return {
        kill = function()
          killed = killed + 1
        end,
      }
    end
    puml.render(0, "ascii", function()
      stale = true
    end)
    puml.preview("svg")
    assert(killed == 1)
    callbacks[1]({ code = 0, stdout = "stale" })
    callbacks[2]({ code = 0, stdout = "<svg/>" })
    assert(vim.wait(1000, function()
      return #calls == 3
    end))
    assert(not stale)
    for i = 1, 2 do
      assert(calls[i].cmd[1]:find("plantuml", 1, true))
      assert(calls[i].opts.env.PLANTUML_SECURITY_PROFILE == "ALLOWLIST")
      assert(calls[i].opts.env["plantuml.allowlist.url"] == "")
    end
    assert(calls[3].cmd[1]:find("xdg-open", 1, true))
    assert(vim.fn.filereadable(calls[3].cmd[2]) == 1)
    puml.export("svg", vim.api.nvim_buf_get_name(0), true)
    assert(#calls == 3, "source export was not blocked")
    puml.render(0, "png", function()
      stale = true
    end)
    vim.api.nvim_buf_delete(0, { force = true })
    assert(killed == 2)
    callbacks[4]({ code = 0, stdout = "stale" })
    vim.wait(50)
    assert(not stale)
    vim.system, vim.notify = system, notify
  end)

  test("token files are optional only when absent, and CRLF is trimmed", function()
    local expand = vim.fn.expand
    local path = root .. "/test-token"
    vim.fn.expand = function()
      return path
    end
    local tokens = require("komi.tokens")
    assert(tokens.get_token("test", { optional = true }) == nil)
    assert(not pcall(tokens.get_token, "test"))
    vim.fn.writefile({ "dummy-token\r" }, path)
    assert(tokens.get_token("test") == "dummy-token")
    vim.fn.writefile({ "   " }, path)
    assert(not pcall(tokens.get_token, "test", { optional = true }))
    vim.fn.expand = expand
  end)

  assert(vim.v.errmsg == "", vim.v.errmsg)
  print(string.format("%d smoke tests passed", passed))
end

local ok, err = xpcall(run, debug.traceback)
if not ok then
  io.stderr:write(err .. "\n")
  vim.cmd("cquit 1")
else
  vim.cmd("qa!")
end
