{lib, ...}: {
  programs.nvf.settings.vim = {
    augroups = [{name = "komi_editor";}];
    autocmds = [
      {
        event = ["BufReadPost" "BufWritePost"];
        pattern = ["*.nix"];
        group = "komi_editor";
        desc = "Enable Otter for embedded Bash or Lua";
        callback = lib.generators.mkLuaInline ''
          function(args)
            require("komi.embedded").refresh(args.buf)
          end
        '';
      }
      {
        event = ["LspAttach"];
        group = "komi_editor";
        desc = "Initialize inlay hints without resetting the buffer's toggle";
        callback = lib.generators.mkLuaInline ''
          function(args)
            local client = vim.lsp.get_client_by_id(args.data.client_id)
            if client and client:supports_method("textDocument/codeAction", args.buf) then
              vim.keymap.set("x", "<leader>la", vim.lsp.buf.code_action, {
                buffer = args.buf, desc = "LSP: Code action on selection",
              })
            end
            if client and client:supports_method("textDocument/inlayHint", args.buf)
                and not vim.b[args.buf].komi_inlay_hints_initialized then
              vim.b[args.buf].komi_inlay_hints_initialized = true
              vim.lsp.inlay_hint.enable(true, { bufnr = args.buf })
            end
          end
        '';
      }
    ];
  };
}
