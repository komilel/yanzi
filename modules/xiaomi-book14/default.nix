# Community platform driver for the Xiaomi Book Pro 14 2026. It binds only when
# DMI and the firmware match, reads the embedded controller, and sets package
# power limits through RAPL. See hosts/koya/README.md for when to enable it.
{
  config,
  lib,
  ...
}: let
  cfg = config.hardware.xiaomi-book14;
  package = config.boot.kernelPackages.callPackage ./package.nix {};
in {
  options.hardware.xiaomi-book14.enable =
    lib.mkEnableOption "the community platform driver for the Xiaomi Book Pro 14 2026";

  config = lib.mkMerge [
    {
      # The mainline driver expects other firmware: reading the power profile
      # returns -EINVAL, which aborts every suspend.
      boot.blacklistedKernelModules = ["bitland_mifs_wmi"];
    }
    (lib.mkIf cfg.enable {
      boot = {
        extraModulePackages = [package];
        kernelModules = ["xiaomi-book14"];
        blacklistedKernelModules = ["redmi_wmi"];
      };
      # Plugging the charger in must not wake a closed laptop.
      services.udev.packages = [package];
      # Both would write the same power limits.
      services.thermald.enable = lib.mkForce false;
    })
  ];
}
