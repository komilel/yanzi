# Kov's login screen. It still runs on a private niri, whatever the desktop is.
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: {
  imports = [inputs.kov.nixosModules.login];

  services.kov-login = {
    enable = true;
    user = "komi";
    wallpaper = ../login.mp4;
    extraNiriConfig = ''
      output "eDP-1" {
        scale 2
      }
    '';
    # A login shell sets up the environment, as niri-session does. uwsm ends
    # the whole session when this command stops.
    command = toString (pkgs.writeShellScript "hyprland-session" ''
      exec ${lib.getExe config.users.users.komi.shell} -lc \
        'exec uwsm start -e -D Hyprland hyprland.desktop'
    '');
  };
}
