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

  wemeetNiri = pkgs.wemeet.overrideAttrs (old: {
    pname = "wemeet-ssfix";

    # WeMeet 3.26.10.401 x86_64: wait for SelectSources to reply before Start.
    # GodKeawa/wemeet-bin-wayland-screenshare-fix, screenshare-fix/patch.py,
    # hunk 0 only. Keep BGRx; the colour workaround breaks negotiation here.
    postInstall =
      (old.postInstall or "")
      + ''
        mod="$out/app/wemeet/bin/modules/screen_share/libscreen_share_module.so"
        patchAt() {
          printf '%b' "$2" | dd of="$mod" bs=1 seek="$1" conv=notrunc status=none
        }

        # Check both the original and the verified P0 bytes before autoPatchelf.
        echo "b3296906e5aba1a0b4297cd6e59b4ba19519e56de912b2ea0c5a23f3a252e7ed  $mod" | sha256sum -c -
        patchAt $((0x43d2fa)) '\x5d'
        patchAt $((0x43d331)) '\x60\xfb'
        patchAt $((0x43d336)) '\x89\xfe\x48\x83\xc6\x18\xe9\x10\x00\x00\x00'
        patchAt $((0x43d357)) '\xe2\x08'
        patchAt $((0x43dc38)) '\xe9\xec\xf6\xff'
        echo "64bc0a7800bf92ff6515bb78965fff8d5d8bb9dc85a048611d5543b2ce321d8d  $mod" | sha256sum -c -
      '';

    # Run Qt on XWayland and skip nixpkgs' legacy Wayland preload hook.
    # WeMeet's own portal implementation loads PipeWire via dlopen.
    preFixup =
      (old.preFixup or "")
      + ''
        rm "$out/bin/wemeet-xwayland"
        wrapProgram "$out/bin/wemeet" \
          --unset WAYLAND_DISPLAY \
          --set XDG_SESSION_TYPE x11 \
          --set QT_QPA_PLATFORM xcb \
          --set WEMEET_XWAYLAND 1 \
          --prefix LD_LIBRARY_PATH : ${pkgs.lib.getLib pkgs.pipewire}/lib
      '';
  });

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
      wemeetNiri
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
      nvtop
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
