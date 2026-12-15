{
  nixpkgs.config.allowUnfree = true;
  # Zotero 10 bundles this EOL runtime; remove once Zotero uses a supported ESR.
  nixpkgs.config.permittedInsecurePackages = [
    "firefox-esr-140-bin-unwrapped-140.17.0esr"
  ];

  nix = {
    settings = {
      experimental-features = ["nix-command" "flakes"];
      auto-optimise-store = true;
      trusted-users = ["root" "komi"];
    };

    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
  };

  systemd.services.nix-daemon.environment = {
    HTTP_PROXY = "http://127.0.0.1:10809";
    HTTPS_PROXY = "http://127.0.0.1:10809";
    NO_PROXY = "127.0.0.1,localhost";
    http_proxy = "http://127.0.0.1:10809";
    https_proxy = "http://127.0.0.1:10809";
    no_proxy = "127.0.0.1,localhost";
  };
}
