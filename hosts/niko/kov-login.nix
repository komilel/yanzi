# Kov's own login screen, in place of a display manager (kov: docs/login.md).
{inputs, ...}: {
  imports = [inputs.kov.nixosModules.login];

  services.kov-login = {
    enable = true;
    user = "komi";
    # LiveWalls/evelyn at 1080p, the most vppr plays.
    wallpaper = ../login.mp4;
    # As in home/modules/niri/config.kdl.
    extraNiriConfig = ''
      output "eDP-1" {
        mode "2560x1600@120.000"
        scale 2
      }
    '';
  };
}
