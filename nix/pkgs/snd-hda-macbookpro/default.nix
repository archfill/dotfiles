# MacBook Pro (CS8409) の内蔵スピーカー用ドライバ (davidjo/snd_hda_macbookpro)。
# 上流のインストールスクリプトと同じく、カーネルソースの sound/hda を取り出して
# パッチを当て、snd-hda-codec-cs8409 を作り直して in-tree 版より優先させる (updates/)。
{
  lib,
  stdenv,
  fetchFromGitHub,
  kernel,
  kernelModuleMakeFlags,
  xz,
}:

stdenv.mkDerivation {
  pname = "snd-hda-macbookpro";
  version = "0-unstable-2026-11-14";

  src = fetchFromGitHub {
    owner = "davidjo";
    repo = "snd_hda_macbookpro";
    rev = "1931615d723899f64b352e9e7ed2368c21c49728";
    hash = "sha256-lpzhaw57AyWO/Kcwc7lhI7ZbW4l6WFYG0saWOjcRmPk=";
  };

  # カーネル側でジャックテーブル (codec->jacktbl) が snd_array から連結リストに
  # 変わったため、ドライバが hda_jack.c から写している関数を合わせる (上流未対応)
  patches = [ ./jacktbl-linked-list.patch ];

  nativeBuildInputs = kernel.moduleBuildDependencies ++ [ xz ];
  makeFlags = kernelModuleMakeFlags;

  buildPhase = ''
    runHook preBuild
    hda=build/hda
    mkdir -p build
    tar -xf ${kernel.src} --wildcards --strip-components=2 -C build '*/sound/hda'

    for m in Makefile common/Makefile codecs/Makefile codecs/cirrus/Makefile; do
      mv "$hda/$m" "$hda/$m.orig"
    done
    cp makefiles/Makefile "$hda/Makefile"
    cp makefiles/Makefile_common "$hda/common/Makefile"
    cp makefiles/Makefile_codecs "$hda/codecs/Makefile"
    cp makefiles/Makefile_cirrus "$hda/codecs/cirrus/Makefile"
    cp patch_cirrus/{cirrus_apple.h,patch_cirrus_boot84.h,patch_cirrus_new84.h,patch_cirrus_real84.h,patch_cirrus_hda_generic_copy.h,patch_cirrus_real84_i2c.h} \
      "$hda/codecs/cirrus/"
    (cd "$hda" && patch -p1 < ../../patch_cs8409.c.diff && patch -p1 < ../../patch_cs8409.h.diff)

    # 上流 Makefile の既定のビルドフラグ
    make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build $makeFlags \
      CFLAGS_MODULE="-DAPPLE_PINSENSE_FIXUP -DAPPLE_CODECS -DCONFIG_SND_HDA_RECONFIG=1 -Wno-unused-variable -Wno-unused-function" \
      M="$PWD/$hda" modules
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm644 build/hda/codecs/cirrus/snd-hda-codec-cs8409.ko \
      "$out/lib/modules/${kernel.modDirVersion}/updates/snd-hda-codec-cs8409.ko"
    runHook postInstall
  '';

  meta = {
    description = "Patched CS8409 HDA codec driver for MacBook Pro internal speakers";
    homepage = "https://github.com/davidjo/snd_hda_macbookpro";
    license = lib.licenses.gpl2Only;
    platforms = [ "x86_64-linux" ];
  };
}
