# Koya: Xiaomi Book Pro 14 2026

Not yet tried on the laptop itself. The full system was booted in a VM, and these
install steps were rehearsed there with a small one. "First checks" needs the
laptop.

## Before installing (on Niko)

The system must be built on Niko: a fresh install has no proxy, no kov or kilex
checkout, and no secrets.

1. Boot a NixOS USB stick on the laptop. In its boot menu press `e` and append
   `i8042.nopnp=1 i8042.dumbkbd=1 xe.enable_psr=0`, or use a USB keyboard.
   Turn Secure Boot off (the firmware wants a UEFI password set first).
2. Partition. **This erases the disk**; check its name with `lsblk`.
   A 1 GiB EFI partition, and the rest for the system:

   ```sh
   sgdisk -o -n1:0:+1G -t1:ef00 -n2:0:0 /dev/nvme0n1
   mkfs.vfat -F32 -n KOYA-BOOT /dev/nvme0n1p1
   mkfs.ext4 -L koya /dev/nvme0n1p2
   mount /dev/disk/by-label/koya /mnt
   mount --mkdir -o umask=0077 /dev/disk/by-label/KOYA-BOOT /mnt/boot
   ```
3. Give Koya its own secrets key. Without it `/run/zed-ca` is missing and every
   TLS client fails, as `SSL_CERT_FILE` points there.

   ```sh
   mkdir -p /mnt/var/lib/sops-nix
   nix-shell -p age --run 'age-keygen -o /mnt/var/lib/sops-nix/key.txt'
   chmod 600 /mnt/var/lib/sops-nix/key.txt
   ```

   A recent age prints a public key of about 2000 characters; that is fine.
   On Niko add it to `.sops.yaml`, run
   `sops updatekeys secrets/secrets.yaml` and commit.

## Install

Set a root password in the installer (`passwd`), then on Niko:

```sh
nix build .#nixosConfigurations.Koya.config.system.build.toplevel
nix copy --to 'ssh://root@LAPTOP?remote-store=/mnt' ./result
readlink -f result
```

On the laptop, with that path:

```sh
nixos-install --no-root-passwd --system /nix/store/...-nixos-system-Koya-...
nixos-enter -c 'passwd komi'   # the login screen needs it
```

Then copy `/var/lib/shluz` (the proxy; as root) and clone `~/yanzi`,
`~/Projs/kov` and `~/Projs/kilex` to the same paths. Without `~/yanzi` Hyprland
uses the copy in the store, so nothing hot-reloads.
`home/modules/niri/private.kdl` is not in Git; its binds belong in
`home/modules/hyprland/private.lua`.

## First checks

- **Lid**: close it. If it does not suspend, or `powerprofilesctl` fails, set
  `hardware.xiaomi-book14.enable = true;` (modules/xiaomi-book14).
- **Suspend**: only s2idle works; never set `mem_sleep_default=deep`.
  Check Wi-Fi after resume.
- **Touchpad**: if dead, `intel_quicki2c` may have taken it; blacklist it. Its
  name in `hyprctl devices` must match the one in hyprland/config.lua.
- **Sound**: a silent default is usually "Deepbuffer Jack Out"; pick Speaker.
  The 3.5 mm jack may stay silent until kernel 7.4 (rt721 fix e2eb4873b901).
- **Screen**: try without `xe.enable_psr=0`. Scale 2.5 is the next clean step.
- **Fingerprint**: `fprintd-enroll -f right-index-finger komi`.
- **Battery**: `wifi.powersave`, blur passes and noise are the first candidates.
