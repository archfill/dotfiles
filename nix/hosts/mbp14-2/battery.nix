{ config, pkgs, ... }:

let
  applesmcChargeLimit = config.boot.kernelPackages.callPackage ../../pkgs/applesmc-charge-limit { };
in
{
  # 標準カーネルの applesmc は SMC の充電上限 (BCLM) を書き換えられないため、
  # BAT0/charge_control_end_threshold を足した applesmc / sbs で置き換える
  boot.extraModulePackages = [ applesmcChargeLimit ];

  services.tlp = {
    # TLP 同梱の 60-macbook は Apple Silicon 専用なので、Intel Mac (applesmc) 用の
    # 電池プラグインを足す。fixup で PATH を差し込む対象 (bat.d/*) に入るよう、
    # 上流の postInstall より前に置く
    package = pkgs.tlp.overrideAttrs (old: {
      postInstall = ''
        install -Dm755 ${../../pkgs/applesmc-charge-limit/tlp-bat-plugin} \
          $out/share/tlp/bat.d/58-applesmc
      ''
      + (old.postInstall or "");
    });

    # つなぎっぱなしで満充電を保つとバッテリーが劣化しやすいため 80% で止める。
    # 一時的に満充電にするには `sudo tlp fullcharge` (次の起動で 80% に戻る)。
    # 充電の再開は SMC が決めるため START_CHARGE_THRESH_BAT0 は効かない
    settings.STOP_CHARGE_THRESH_BAT0 = 80;
  };
}
