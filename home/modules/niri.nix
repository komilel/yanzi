{
  config,
  kov,
  pkgs,
  ...
}: let
  # Use a regular file: vppr reports the canonical path, which kov-session
  # compares to the startup argument. nixos-artwork exposes a symlink.
  wallpaper = pkgs.runCommand "yanzi-kov-wallpaper.png" {} ''
    cp ${pkgs.nixos-artwork.wallpapers.nineish-dark-gray.gnomeFilePath} "$out"
  '';
  privateConfig = "${config.home.homeDirectory}/yanzi/home/modules/niri/private.kdl";
  publicConfig = pkgs.writeText "yanzi-niri-kov.kdl" (builtins.replaceStrings
    ["@kov-private@" "@kov-glass@" "@kov-session@" "@kov-wallpaper@"]
    (map builtins.toJSON [privateConfig "${kov}/share/kov/niri-glass.kdl" "${kov}/bin/kov-session" wallpaper])
    (builtins.readFile ./niri/kov.kdl));
in {
  # Pin Kov's public config to this generation. Keep config.kdl for older
  # generations that still read the checkout through an out-of-store symlink.
  # The private include stays outside the store and is optional.
  xdg.configFile."niri".source = pkgs.runCommand "yanzi-niri-kov" {} ''
    mkdir -p "$out"
    cp ${publicConfig} "$out/config.kdl"
  '';

  # Keep the existing Noctalia preferences available for rollback.
  xdg.configFile."noctalia/config.toml".text = ''
    [shell]
    polkit_agent = true

    [lockscreen]
    fingerprint = true
  '';
}
