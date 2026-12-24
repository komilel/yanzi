{
  config,
  kov,
  pkgs,
  ...
}: let
  wallpaper = import ./kov-wallpaper.nix {inherit pkgs;};
  configDir = "${config.home.homeDirectory}/yanzi/home/modules/niri";
in {
  # Pin generation-specific Kov paths, but let niri watch the editable settings in place.
  xdg.configFile."niri".source = pkgs.writeTextDir "config.kdl" ''
    include optional=true ${builtins.toJSON "${configDir}/private.kdl"}
    include "${kov}/share/kov/niri-glass.kdl"
    spawn-at-startup "${kov}/bin/kov-session" "--polkit" "--clipboard" "--lock" "--idle" "--wallpaper" "${wallpaper}"
    include ${builtins.toJSON "${configDir}/config.kdl"}
  '';

  # Keep the existing Noctalia preferences available for rollback.
  xdg.configFile."noctalia/config.toml".text = ''
    [shell]
    polkit_agent = true

    [lockscreen]
    fingerprint = true
  '';
}
