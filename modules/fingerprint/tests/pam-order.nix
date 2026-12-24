# Fingerprints only where they were asked for, and never instead of a password.
{
  lib,
  runCommand,
  services,
}: let
  auth = name: lib.filter (lib.hasPrefix "auth ") (lib.splitString "\n" services.${name}.text);
  fingerprint = name: lib.filter (lib.hasInfix "pam_fprintd") (auth name);
  passwordOnly = ["login" "sshd" "su" "kov-login" "kov-desktop" "kov-greeter"];
  optedIn = ["sudo" "polkit-1"];
in
  assert lib.all (name: fingerprint name == []) passwordOnly;
  assert lib.all (name:
    lib.length (fingerprint name)
    == 1
    && lib.hasInfix " sufficient " (lib.head (fingerprint name))
    && lib.any (lib.hasInfix "pam_unix.so") (auth name))
  optedIn;
    runCommand "fingerprint-pam-regressions" {} "touch $out"
