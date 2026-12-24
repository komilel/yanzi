# Xiaomi Book Pro 14 2026. Installing and first checks: README.md.
{
  imports = [
    ../common.nix
    ./hardware.nix
    ./kov-login.nix
    ../../modules/nixos/hyprland.nix
  ];

  networking.hostName = "Koya";

  # Goodix 27c6:6890, supported by stock libfprint. Kov verifies login and
  # lockscreen fingerprints itself; only these PAM services ask for one.
  services.fprintd = {
    enable = true;
    enablePam = false;
  };
  security.pam.services = {
    sudo.fprintAuth = true;
    polkit-1.fprintAuth = true;
  };

  # The NixOS release this machine was installed with. Never change it.
  system.stateVersion = "27.05";
}
