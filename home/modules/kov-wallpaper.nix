# Use a regular file: vppr reports the canonical path, which kov-session
# compares to the startup argument. nixos-artwork exposes a symlink.
{pkgs}:
pkgs.runCommand "yanzi-kov-wallpaper.png" {} ''
  cp ${pkgs.nixos-artwork.wallpapers.nineish-dark-gray.gnomeFilePath} "$out"
''
