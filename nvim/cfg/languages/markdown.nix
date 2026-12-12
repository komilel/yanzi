{
  pkgs,
  lib,
  ...
}: {
  programs.nvf.settings.vim = {
    # Do not let the session's .NET 10 environment override Marksman's packaged runtime.
    lsp.servers.marksman.cmd = lib.mkForce [
      (lib.getExe' pkgs.coreutils "env")
      "-u"
      "DOTNET_ROOT"
      "-u"
      "DOTNET_ROOT_X64"
      (lib.getExe pkgs.marksman)
      "server"
    ];

    languages = {
      markdown = {
        enable = true;

        treesitter.enable = true;

        lsp.enable = true;

        format = {
          enable = true;
          type = ["prettier"];
        };

        extensions = {
          render-markdown-nvim = {
            enable = true;

            setupOpts = {
              preset = "lazy";
              heading = {
                sign = false;
                icons = [];
              };
              file_types = ["markdown" "codecompanion"];
            };
          };
        };
      };
    };
  };
}
