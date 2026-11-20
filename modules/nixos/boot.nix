{
  boot = {
    loader = {
      systemd-boot.enable = true;
      efi = {
        canTouchEfiVariables = true;
        efiSysMountPoint = "/boot";
      };
    };

    supportedFilesystems = ["ntfs"];

    binfmt.emulatedSystems = ["armv7l-linux" "aarch64-linux"];
    binfmt.preferStaticEmulators = false;

    kernel.sysctl = {
      "fs.inotify.max_user_watches" = 1048576;
      # Zram swap is nearly free, so bias the kernel toward using it.
      "vm.swappiness" = 100;
    };

    # Keep normal button/logind handling; this extra driver can send a direct
    # power-off signal on lid-open resume (NixOS/nixpkgs#577729).
    blacklistedKernelModules = ["tiny_power_button"];

    extraModprobeConfig = ''
      options rtw89_core disable_ps_mode=Y
    '';
  };

  # Compressed RAM swap takes priority over the NVMe swap partition.
  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 50;
  };

  powerManagement = {
    enable = true;
    powertop.enable = false;
  };
}
