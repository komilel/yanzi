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
in {
  # Pin the public config to this generation; the optional private include stays outside the store.
  xdg.configFile."niri".source = pkgs.writeTextDir "config.kdl" (builtins.replaceStrings
    ["@kov-private@" "@kov-glass@" "@kov-session@" "@kov-wallpaper@"]
    (map builtins.toJSON [privateConfig "${kov}/share/kov/niri-glass.kdl" "${kov}/bin/kov-session" wallpaper])
    (builtins.readFile ./niri/config.kdl));

  # Keep the existing Noctalia preferences available for rollback.
  xdg.configFile."noctalia/config.toml".text = ''
    [shell]
    polkit_agent = true

    [lockscreen]
    fingerprint = true
  '';
}
