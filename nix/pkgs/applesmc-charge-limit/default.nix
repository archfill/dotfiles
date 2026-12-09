# Intel Mac の充電上限 (SMC の BCLM) を扱えるようにした applesmc / sbs。
# 使っているカーネルの applesmc.c / sbs.c をそのまま取り出し、充電上限に要る分だけを
# パッチで足して in-tree 版を置き換える (updates/)。発想は c---/applesmc-next だが、
# 同梱の古い applesmc.c は使わず、ファン・温度センサーなどはカーネルの最新のまま
{
  lib,
  stdenv,
  kernel,
  kernelModuleMakeFlags,
  xz,
}:

stdenv.mkDerivation {
  pname = "applesmc-charge-limit";
  inherit (kernel) version;

  src = kernel.src;

  nativeBuildInputs = kernel.moduleBuildDependencies ++ [ xz ];
  makeFlags = kernelModuleMakeFlags;

  unpackPhase = ''
    runHook preUnpack
    mkdir -p applesmc sbs
    tar -xf $src --wildcards --strip-components=3 -C applesmc '*/drivers/hwmon/applesmc.c'
    tar -xf $src --wildcards --strip-components=3 -C sbs '*/drivers/acpi/sbs.c' '*/drivers/acpi/sbshc.h'
    runHook postUnpack
  '';

  patches = [
    # sbs の電池に他のドライバが属性を足せるようにする (battery_hook_register の sbs 版)
    ./sbs-hook-api.patch
    # BCLM を charge_control_end_threshold として sbs の電池に足す (BCLM がある機種だけ)
    ./applesmc-charge-limit.patch
  ];

  buildPhase = ''
    runHook preBuild
    echo 'obj-m += applesmc.o' > applesmc/Kbuild
    echo 'ccflags-y += -I$(src)/../sbs' >> applesmc/Kbuild
    echo 'obj-m += sbs.o' > sbs/Kbuild
    printf 'obj-y += sbs/ applesmc/\n' > Kbuild
    make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build $makeFlags \
      M="$PWD" modules
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    for m in applesmc sbs; do
      install -Dm644 "$m/$m.ko" "$out/lib/modules/${kernel.modDirVersion}/updates/$m.ko"
    done
    runHook postInstall
  '';

  meta = {
    description = "applesmc / sbs with battery charge limit (SMC BCLM) for Intel Macs";
    license = lib.licenses.gpl2Only;
    platforms = [ "x86_64-linux" ];
  };
}
