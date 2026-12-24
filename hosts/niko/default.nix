# Redmi Book Pro 14 2022 (Ryzen, Radeon 680M).
{
  inputs,
  system,
  ...
}: {
  imports = [
    ../common.nix
    ./hardware.nix
    ./kov-login.nix
    ../../modules/fingerprint
    ../../modules/nixos/niri.nix
  ];

  networking.hostName = "Niko";

  services.fingerprint-ocv = {
    enable = true;
    # Kov verifies login and lockscreen fingerprints directly over D-Bus. Keep the
    # password-only "login" stack and opt in only these local PAM consumers.
    pamServices = ["sudo" "polkit-1"];
  };

  # Temporary: linux-firmware 20260910 fails to load DMCUB on this Radeon 680M.
  nixpkgs.overlays = [
    (_final: _prev: {
      linux-firmware = inputs.nixpkgs-firmware.legacyPackages.${system}.linux-firmware;
    })
  ];

  # Wi-Fi: Realtek RTL8852BE.
  boot.extraModprobeConfig = ''
    options rtw89_core disable_ps_mode=Y
  '';

  # This option defines the first version of NixOS you have installed on this particular machine,
  # and is used to maintain compatibility with application data (e.g. databases) created on older NixOS versions.
  #
  # Most users should NEVER change this value after the initial install, for any reason,
  # even if you've upgraded your system to a new NixOS release.
  #
  # This value does NOT affect the Nixpkgs version your packages and OS are pulled from,
  # so changing it will NOT upgrade your system - see https://nixos.org/manual/nixos/stable/#sec-upgrading for how
  # to actually do that.
  #
  # This value being lower than the current NixOS release does NOT mean your system is
  # out of date, out of support, or vulnerable.
  #
  # Do NOT change this value unless you have manually inspected all the changes it would make to your configuration,
  # and migrated your data accordingly.
  #
  # For more information, see `man configuration.nix` or https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion .
  system.stateVersion = "24.11"; # Did you read the comment?
}
