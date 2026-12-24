# Settings shared by every machine. Hardware and the compositor belong to the
# host: see <name>/default.nix.
{
  config,
  inputs,
  kov,
  pkgs,
  system,
  ...
}: {
  imports = [
    ../modules/nixos
    ../nvim/configuration.nix
    ../profiles/school.nix
  ];

  # logind owns lid-triggered suspend; do not suspend when docked.
  services.logind.settings.Login = {
    HandleLidSwitch = "suspend";
    HandleLidSwitchExternalPower = "suspend";
    HandleLidSwitchDocked = "ignore";
  };

  time.timeZone = "Asia/Singapore";

  i18n.defaultLocale = "en_US.UTF-8";

  users.users.komi = {
    isNormalUser = true;
    shell = pkgs.zsh;
    extraGroups = ["wheel" "adbusers" "scanner" "lp" "docker" "networkmanager" "shluz"];
  };

  programs.zsh.enable = true;

  environment.systemPackages = with pkgs;
    [
      # Base system and administration
      vim
      wget
      bluez
      bluez-tools
      busybox
      pulseaudio
      powertop
      hplipWithPlugin
      inetutils
      samba
      cifs-utils
      exfatprogs
      pciutils
      wireguard-tools

      # Session infrastructure
      labwc
      adwaita-icon-theme

      # System-wide dictionaries
      hyphen
      hyphenDicts.ru_RU
      hunspell
      hunspellDicts.ru_RU

      # Flakes
      kov
      inputs.kilex.packages.${system}.default
    ]
    ++
    # Import all scripts from a directory and
    # Add them as packages
    map (scr: import scr {inherit pkgs config;}) (pkgs.lib.filesystem.listFilesRecursive ../scripts);

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    XDG_SESSION_TYPE = "wayland";
    EDITOR = "nvim";
    DICPATH = "/run/current-system/sw/share/hunspell:/run/current-system/sw/share/hyphen";

    # Proxy envvars
    HTTP_PROXY = "http://127.0.0.1:10809";
    HTTPS_PROXY = "http://127.0.0.1:10809";
    NO_PROXY = "127.0.0.1,localhost,osds.digital,open.bigmodel.cn";
    http_proxy = "http://127.0.0.1:10809";
    https_proxy = "http://127.0.0.1:10809";
    no_proxy = "127.0.0.1,localhost,osds.digital,open.bigmodel.cn";
  };

  environment.pathsToLink = [
    "/share/hunspell"
    "/share/myspell"
    "/share/hyphen"
  ];
}
