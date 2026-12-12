{
  pkgs,
  lib,
  ...
}: {
  imports = [
    ./markdown.nix
  ];

  programs.nvf.settings.vim = {
    # The wrapper appends these to PATH so project toolchains still win.
    extraPackages = with pkgs; [
      go
      cargo
      rustc
      rustfmt
      zig
    ];

    # Work around the pinned NVF StyLua preset referencing an undefined global `util`.
    # Reuse its normal arguments so selection formatting respects the same indent style.
    formatter.conform-nvim.setupOpts.formatters.stylua.range_args = lib.mkForce (lib.generators.mkLuaInline ''
      function(self, ctx)
        local start_offset, end_offset = require("conform.util").get_offsets_from_range(ctx.buf, ctx.range)
        return vim.list_extend(self.args(self, ctx), {
          "--range-start", tostring(start_offset),
          "--range-end", tostring(end_offset),
        })
      end
    '');

    diagnostics.nvim-lint = {
      linters_by_ft = lib.genAttrs ["javascript" "javascriptreact" "typescript" "typescriptreact"] (_: ["eslint"]);
      # eslint_d cannot write its daemon state next to the read-only Nix fallback package.
      linters.eslint = {
        cmd = lib.getExe' pkgs.eslint "eslint";
        required_files = [
          "eslint.config.js"
          "eslint.config.mjs"
          "eslint.config.cjs"
          "eslint.config.ts"
          "eslint.config.mts"
          "eslint.config.cts"
          ".eslintrc"
          ".eslintrc.js"
          ".eslintrc.cjs"
          ".eslintrc.json"
          ".eslintrc.yml"
          ".eslintrc.yaml"
        ];
      };
      lint_function = lib.generators.mkLuaInline ''
        function(bufnr) require("komi.lint").run(bufnr) end
      '';
    };

    # Prefer a nested compilation database over a parent monorepo's .git.
    lsp.servers.clangd.root_dir = lib.generators.mkLuaInline ''
      function(bufnr, on_dir)
        local project = require("komi.project")
        on_dir(project.nearest(bufnr, { "compile_commands.json", "compile_flags.txt", ".clangd" })
          or project.root(bufnr))
      end
    '';

    languages = {
      enableFormat = true;
      enableTreesitter = true;
      enableExtraDiagnostics = true;

      nix = {
        enable = true;
        extraDiagnostics.enable = true;
        format.enable = true;
        lsp = {
          enable = true;
          servers = ["nixd"];
        };
      };

      bash.enable = true;

      clang = {
        enable = true;
        lsp.servers = ["clangd"];
        format.type = ["clang-format"];
        extraDiagnostics.enable = false; # clangd owns C/C++ diagnostics.
        dap.enable = false; # Use the shared CodeLLDB launcher instead of NVF's lldb preset.
      };

      json.enable = true;

      sql.enable = true;

      html.enable = true;

      css.enable = true;

      typescript = {
        enable = true;
        extraDiagnostics.enable = false; # Use the project-aware ESLint CLI above.
      };
      # NVF separates JSX/TSX parsers, formatting and LSP filetypes.
      tsx = {
        enable = true;
        extraDiagnostics.enable = false; # Do not silently introduce Biome alongside ESLint.
      };

      go.enable = true;

      lua.enable = true;

      zig.enable = true;

      python.enable = true;

      rust = {
        enable = true;
        extensions.crates-nvim.enable = true;
      };

      toml.enable = true;

      xml.enable = true;
    };
  };
}
