# Imported by the hosts that run Hyprland; its settings are in
# home/modules/hyprland.
{
  programs.hyprland = {
    enable = true;
    # Runs the compositor as a user service, as niri-session does.
    withUWSM = true;
  };

  # Applications share the compositor's unit. When the kernel kills one for
  # memory, the default policy would end the whole session.
  systemd.user.services."wayland-wm@".serviceConfig.OOMPolicy = "continue";

  xdg.portal.config.hyprland = {
    default = ["hyprland" "gtk"];
    "org.freedesktop.impl.portal.Secret" = "gnome-keyring";
  };
}
