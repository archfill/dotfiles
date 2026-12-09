{ lib, pkgs, ... }:

let
  t1bridge = pkgs.callPackage ../../pkgs/t1bridge { };
  source = import ../../pkgs/t1bridge/source.nix { inherit (pkgs) fetchFromGitHub; };

  # 上流の Touch ID 用ユニットはサンドボックス設定が細かいので書き写さず、
  # そのまま使ってパスだけ Nix のものに置き換える
  touchidUnits =
    pkgs.runCommand "t1bridge-touchid-units"
      {
        units = [
          "t1-ncm-ready@.service"
          "t1-xart-storage@.service"
          "t1bridge-keybag.service"
          "t1-touchid-auth.service"
          "t1-touchid-auth.socket"
          "t1bridge-fingerprint.socket"
          "t1bridge-import.service"
        ];
      }
      ''
        mkdir -p $out/lib/systemd/system $out/lib/udev/rules.d
        for u in $units; do
          substitute ${source.src}/systemd/$u $out/lib/systemd/system/$u \
            --replace-quiet /usr/lib/t1bridge/ ${t1bridge}/lib/t1bridge/ \
            --replace-quiet /usr/bin/t1bridge ${t1bridge}/bin/t1bridge \
            --replace-quiet /usr/bin/systemctl /run/current-system/sw/bin/systemctl
        done
        # T1 の専用ネットワーク (NCM) を NetworkManager の管理から外し、xART を起動する
        cp ${source.src}/systemd/90-t1bridge-xart.rules $out/lib/udev/rules.d/
      '';

  # fprintd から T1Bridge の認証の仲介を使う libfprint のドライバ (t1bridge) と、
  # それに合わせた fprintd。上流の Arch パッケージと同じパッチを、同じ版に当てる
  arch = "${source.src}/packaging/arch";
  libfprint = pkgs.libfprint.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      "${arch}/libfprint-t1bridge/0001-Add-T1Bridge-fingerprint-driver.patch"
      "${arch}/libfprint-t1bridge/0002-Use-relative-test-helper-path.patch"
    ];
  });
  fprintd = (pkgs.fprintd.override { inherit libfprint; }).overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      "${arch}/fprintd-t1bridge/0001-Honor-driver-native-duplicate-detection.patch"
      "${arch}/fprintd-t1bridge/0002-Fix-tests-for-current-GLib.patch"
    ];
  });
in
{
  services.fprintd = {
    enable = true;
    package = fprintd;
    # PAM (sudo / ロック画面など) で指紋を使うかは、登録して動作を確かめてから決める
    enablePam = false;
  };

  # sudo と Polkit (管理者権限の確認) で指紋を使う。pam_fprintd は pam_unix より前の
  # sufficient なので、指紋で通らなければそのままパスワードを聞く。指紋を待つ間は
  # パスワードを聞かないため、回数と待ち時間を短くする。
  # DMS のロック画面は独自の PAM 設定で指紋とパスワードを並行して扱うので、ここでは触らない
  # (DMS の設定画面の Lock Screen で有効にする)
  security.pam.services =
    lib.genAttrs
      [
        "sudo"
        "polkit-1"
      ]
      (_: {
        fprintAuth = true;
        rules.auth.fprintd.settings = {
          max-tries = 2;
          timeout = 10;
        };
      });

  systemd.packages = [ touchidUnits ];
  services.udev.packages = [ touchidUnits ];

  # 上流の preset と同じく、認証の仲介はソケットで起動する。
  # keybag の中継と xART は T1 の専用ネットワークが現れたときに起動される
  systemd.sockets.t1-touchid-auth.wantedBy = [ "sockets.target" ];
  systemd.sockets.t1bridge-fingerprint.wantedBy = [ "sockets.target" ];

  # 上流は udev ルール (90-t1bridge-xart.rules) で xART を起動するが、起動時には
  # ルールが効かず xART が立ち上がらなかった (後から udev を再実行すると効く)。
  # インターフェイス名はこの機体で固定なので、ネットワーク機器の出現に直接ひも付ける
  systemd.services."t1-xart-storage@enp0s20f0u3c2i4" = {
    overrideStrategy = "asDropin";
    wantedBy = [ "sys-subsystem-net-devices-enp0s20f0u3c2i4.device" ];
  };

  # 上流の tmpfiles (t1bridge.conf) から /run/t1bridge 以外 (t1bridge.nix で作成済み)
  systemd.tmpfiles.rules = [
    "d /var/lib/t1bridge 0700 root root -"
    "d /var/lib/t1bridge/machine-data 0700 root root -"
    "d /var/lib/t1bridge/touch-id 0700 root root -"
    "d /var/lib/t1bridge/touch-id/catacombs 0700 root root -"
    "d /var/lib/t1bridge/touch-id/xart 0700 root root -"
    "f /run/lock/t1-touchid-sep.lock 0600 root root -"
  ];

  # udev の NM_UNMANAGED は NetworkManager が機器を見つけたときしか読まれず、
  # 起動順によっては DHCP を試み続ける (IPv6 のアドレス生成も止められる) ので明示する
  networking.networkmanager.unmanaged = [ "driver:apple_t1_ncm" ];
  # t1-ncm-ready は IPv6 のリンクローカルアドレスを待つので、カーネルに生成させる
  # (systemd-sysctl がインターフェイスの出現時に適用する)
  boot.kernel.sysctl."net.ipv6.conf.enp0s20f0u3c2i4.addr_gen_mode" = 0;

  # xART は T1 の専用ネットワークで IPv6 の TCP 61500 番を受ける。
  # 開けるのはこのインターフェイスだけ (名前は USB の位置から決まり、この機体で固定)
  networking.firewall.interfaces."enp0s20f0u3c2i4".allowedTCPPorts = [ 61500 ];
}
