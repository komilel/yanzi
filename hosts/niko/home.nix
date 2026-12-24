{pkgs, ...}: {
  imports = [
    ../../home/home.nix
    ../../home/modules/niri.nix
  ];

  home.packages = [pkgs.rocmPackages.rocm-smi];
}
