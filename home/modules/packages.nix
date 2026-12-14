{
  inputs,
  pkgs,
  system,
  ...
}: let
  onlyofficeWayland = pkgs.symlinkJoin {
    name = "onlyoffice-wayland";
    paths = [pkgs.onlyoffice-desktopeditors];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram $out/bin/onlyoffice-desktopeditors \
        --add-flags "--ozone-platform=wayland" \
        --add-flags "--enable-features=UseOzonePlatform,WaylandWindowDecorations"
    '';
  };

  # The Debian build batches Home layout updates and avoids the resize lag in 1.2.95.
  spotifyDeb = let
    version = "1.3.4.258.gc60b10b0946a";
  in
    pkgs.spotify.overrideAttrs (old: {
      inherit version;
      src = pkgs.fetchurl {
        url = "https://repository.spotify.com/pool/non-free/s/spotify-client/spotify-client_${version}_amd64.deb";
        hash = "sha256-IPMnRB0RsgLILmW2nsmQ72MetmYF2hX0EHbASay3GOQ=";
      };
      nativeBuildInputs = old.nativeBuildInputs ++ [pkgs.dpkg];
      unpackPhase = ''
        runHook preUnpack
        test "$(dpkg-deb -f "$src" Version)" = '1:${version}'
        dpkg-deb -x "$src" unpacked
        cd unpacked
        test -f usr/share/spotify/Apps/xpui.spa
        runHook postUnpack
      '';
    });

  spotifyWayland = pkgs.symlinkJoin {
    name = "spotify-wayland-${spotifyDeb.version}";
    paths = [spotifyDeb];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      rm "$out/bin/spotify"
      makeWrapper ${spotifyDeb}/bin/spotify "$out/bin/spotify" \
        --unset DISPLAY \
        --add-flags "--ozone-platform=wayland"
    '';
  };
in {
  home.packages =
    (with pkgs; [
      # Desktop applications
      telegram-desktop
      vesktop
      mpv-unwrapped
      obsidian
      qview
      qbittorrent
      qalculate-gtk
      thunderbird
      simple-scan
      inkscape-with-extensions
      figma-linux
      gimp
      drawio
      shotcut
      gnome-text-editor
      obs-studio
      gparted
      google-chrome
      libreoffice-stable
      onlyofficeWayland
      spotifyWayland
      remmina
      moonlight-qt
      wechat
      gnome-sound-recorder
      anki-bin
      chatgpt
      antigravity-hub # Google Antigravity App, binary: antigravity
      zotero

      # Desktop utilities
      wl-clipboard
      brightnessctl
      pavucontrol
      file-roller
      hyprpicker
      wev
      btop
      nvtopPackages.amd
      rocmPackages.rocm-smi
      fastfetch
      mpvpaper

      # Shell utilities
      zinit
      lsd
      ghostscript
      sshfs
      kalker
      ffmpeg
      zip
      libwebp
      ripgrep-all
      ripgrep
      fd
      file
      unzip
      jq
      pandoc
      # Broad LaTeX package coverage, PDF engines, latexmk and bibliography tools.
      texliveFull
      qrencode
      sops
      age

      # Development
      gcc
      gnumake
      devenv
      lazygit
      bun
      pnpm
      nodejs
      mqttui
      mqttx
      codex
      claude-code

      # Wine
      wineWow64Packages.unstableFull
      winetricks

      # Gaming
      prismlauncher
      r2modman
    ])
    ++ [
      inputs.zen-browser.packages.${system}.default
      inputs.oglgl.packages.${system}.default
      inputs.llm-agents.packages.${system}.pi
    ];
}
