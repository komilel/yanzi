# Imported by the hosts that run niri; its settings are in home/modules/niri.
{pkgs, ...}: {
  programs.niri.enable = true;

  environment.systemPackages = [pkgs.xwayland-satellite];

  environment.sessionVariables = {
    XDG_CURRENT_DESKTOP = "niri";
    XDG_SESSION_DESKTOP = "niri";
  };

  # niri 26.04's native screencasts are DMA-BUF only. WeMeet needs SHM.
  # This routes ScreenCast for all niri apps; keep niri's other portal defaults.
  xdg.portal = {
    extraPortals = [pkgs.xdg-desktop-portal-hyprland];
    config.niri."org.freedesktop.impl.portal.ScreenCast" = "hyprland";
  };
}
