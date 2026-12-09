{ config, ... }:

{
  # 内蔵スピーカー (CS8409) は標準カーネルのドライバでは鳴らないため、
  # パッチ済みの snd-hda-codec-cs8409 で置き換える
  boot.extraModulePackages = [
    (config.boot.kernelPackages.callPackage ../../pkgs/snd-hda-macbookpro { })
  ];
}
