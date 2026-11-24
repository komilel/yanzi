{
  config,
  lib,
  ...
}: {
  xdg.configFile."niri".source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/yanzi/home/modules/niri";

  xdg.configFile."sysc-walls/daemon.conf".text = ''
    [idle]
    timeout = 300s
    respect_inhibitors = true

    [animation]
    effect = higgs-field
    theme = kanagawa
    follow_shell = false
    datetime = true

    [datetime]
    position = center
  '';

  # Noctalia defaults this off; without an agent polkit cannot ask for the
  # password required to enroll fingerprints (or authorize other desktop tasks).
  xdg.configFile."noctalia/config.toml".text = ''
    [shell]
    polkit_agent = true

    [lockscreen]
    fingerprint = true
  '';
}
