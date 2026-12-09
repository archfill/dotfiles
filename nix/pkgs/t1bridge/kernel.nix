{
  lib,
  stdenv,
  fetchFromGitHub,
  kernel,
  kernelModuleMakeFlags,
}:

let
  source = import ./source.nix { inherit fetchFromGitHub; };
in
stdenv.mkDerivation {
  pname = "t1bridge-kernel";
  inherit (source) version src;

  nativeBuildInputs = kernel.moduleBuildDependencies;
  makeFlags = kernelModuleMakeFlags;

  buildPhase = ''
    runHook preBuild
    export KDIR="${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
    for dir in t1-cfgsel appletbdrm-t1 apple-t1-ncm uvcvideo-t1; do
      make -C "$KDIR" M="$PWD/kernel/$dir" $makeFlags modules
    done
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    export KDIR="${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
    for dir in t1-cfgsel appletbdrm-t1 apple-t1-ncm uvcvideo-t1; do
      make -C "$KDIR" M="$PWD/kernel/$dir" $makeFlags INSTALL_MOD_PATH="$out" INSTALL_MOD_DIR=updates modules_install
    done
    runHook postInstall
  '';

  meta = {
    description = "Apple T1 iBridge kernel modules (t1bridge)";
    homepage = "https://github.com/standardagents/t1bridge";
    license = lib.licenses.gpl2Only;
    platforms = [ "x86_64-linux" ];
  };
}
