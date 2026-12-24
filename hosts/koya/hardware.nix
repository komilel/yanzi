# Xiaomi Book Pro 14 2026: Core Ultra X7 358H, Arc B390, 32 GB, 3120x2080 OLED.
{
  config,
  lib,
  modulesPath,
  pkgs,
  ...
}: {
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
    ../../modules/xiaomi-book14
  ];

  boot = {
    # Sound needs 7.0. The panel is corrupted from 7.1.6 until the fix in
    # 7.2.7, so do not go back to a kernel in between.
    kernelPackages = pkgs.linuxPackages_latest;
    kernelModules = ["kvm-intel"];
    initrd.availableKernelModules = ["nvme" "xhci_pci" "thunderbolt" "usb_storage" "usbhid" "sd_mod"];

    kernelParams = [
      # Without these the built-in keyboard dies as soon as the kernel starts.
      "i8042.nopnp=1"
      "i8042.dumbkbd=1"
      # Panel self refresh flickers. 7.3 turns PSR2 off for GPU b081 of this
      # laptop by itself; try without this parameter, as it costs battery life.
      "xe.enable_psr=0"
    ];
  };

  # Labels are set in README.md, so no UUID has to be copied after formatting.
  fileSystems."/" = {
    device = "/dev/disk/by-label/koya";
    fsType = "ext4";
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-label/KOYA-BOOT";
    fsType = "vfat";
    options = ["fmask=0077" "dmask=0077"];
  };

  swapDevices = [
    {
      device = "/var/lib/swapfile";
      size = 16 * 1024;
    }
  ];

  # Video decoding and encoding for browsers, mpv, OBS and Weylus.
  hardware.graphics.extraPackages = with pkgs; [intel-media-driver vpl-gpu-rt];

  hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
}
