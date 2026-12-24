{
  fetchFromGitHub,
  kernel,
  kernelModuleMakeFlags,
  lib,
  stdenv,
}:
stdenv.mkDerivation {
  pname = "xiaomi-book14";
  version = "1.3.0-${kernel.version}";

  src = fetchFromGitHub {
    owner = "wolf109909";
    repo = "xiaomi-book14-dkms";
    rev = "bc637316c24130a34b7d6a40a4d0d5792edd3b32";
    hash = "sha256-/DKXLvI0W6uoF3LkdpnskN+Q8kveywXr6qb8C+B2Npo=";
  };

  hardeningDisable = ["pic" "format"];
  nativeBuildInputs = kernel.moduleBuildDependencies;
  makeFlags = kernelModuleMakeFlags ++ ["KDIR=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"];

  installPhase = ''
    runHook preInstall
    install -Dm444 xiaomi-book14.ko \
      "$out/lib/modules/${kernel.modDirVersion}/extra/xiaomi-book14.ko"
    install -Dm444 99-xiaomi-book14-adp1-wakeup.rules -t "$out/lib/udev/rules.d"
    runHook postInstall
  '';

  meta = {
    description = "Lid, fans, power profiles and settings key of the Xiaomi Book Pro 14 2026";
    homepage = "https://github.com/wolf109909/xiaomi-book14-dkms";
    license = lib.licenses.gpl2Plus;
    platforms = ["x86_64-linux"];
  };
}
