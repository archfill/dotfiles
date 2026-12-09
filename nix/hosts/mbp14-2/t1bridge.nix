{ config, pkgs, ... }:

let
  t1bridge = pkgs.callPackage ../../pkgs/t1bridge { };
  t1bridge-kernel = config.boot.kernelPackages.callPackage ../../pkgs/t1bridge/kernel.nix { };
in
{
  # T1 の起動イメージ (ESP の /boot/EFI/APPLE/EMBEDDEDOS) はこの機体固有で Nix 管理外。
  # disko で ESP を作り直すと消えて T1 が Recovery Mode (05ac:1281) になるため、
  # 非公開の Forgejo repo (archfill/macbookpro14-2) の firmware/efi/ から戻す (手順は同 repo の README)
  boot.extraModulePackages = [ t1bridge-kernel ];
  boot.kernelModules = [
    "t1_cfgsel"
    "appletbdrm"
  ];

  environment.systemPackages = [ t1bridge ];

  users.groups.t1bridge = { };
  users.users.archfill.extraGroups = [ "t1bridge" ];

  # T1 Touch Bar ディスプレイをメインの Wayland seat (niri) から隔離し、
  # /dev/dri/touchbar 経由で t1-touchbar-hw.service を起動する
  services.udev.extraRules = ''
    ACTION=="add|change", SUBSYSTEM=="drm", KERNEL=="card[0-9]*", \
      SUBSYSTEMS=="usb", ATTRS{idVendor}=="05ac", ATTRS{idProduct}=="8600", \
      ENV{ID_SEAT}="seat-touchbar", TAG+="seat", TAG+="seat-touchbar", \
      TAG-="master-of-seat", TAG-="uaccess", \
      SYMLINK+="dri/touchbar", TAG+="systemd", \
      ENV{SYSTEMD_WANTS}="t1-touchbar-hw.service"
  '';

  systemd.tmpfiles.rules = [
    "d /run/t1bridge 0750 root t1bridge -"
  ];

  systemd.sockets.t1-touchbar-hw = {
    description = "T1Bridge Touch Bar hardware socket";
    bindsTo = [ "dev-dri-touchbar.device" ];
    after = [ "dev-dri-touchbar.device" ];
    socketConfig = {
      ListenSequentialPacket = "/run/t1bridge/touchbar.sock";
      SocketUser = "root";
      SocketGroup = "t1bridge";
      SocketMode = "0660";
      DirectoryMode = "0750";
      RemoveOnStop = true;
    };
  };

  systemd.services.t1-touchbar-hw = {
    description = "T1Bridge Touch Bar hardware service";
    bindsTo = [ "dev-dri-touchbar.device" ];
    requires = [ "t1-touchbar-hw.socket" ];
    after = [
      "dev-dri-touchbar.device"
      "t1-touchbar-hw.socket"
    ];
    wantedBy = [ "multi-user.target" ];
    unitConfig.StartLimitIntervalSec = 0;
    serviceConfig = {
      EnvironmentFile = "-/etc/t1bridge/diagnostics.conf";
      Type = "simple";
      ExecStart = "${t1bridge}/bin/t1-touchbar-hw";
      Sockets = "t1-touchbar-hw.socket";
      User = "root";
      Group = "t1bridge";
      RuntimeDirectory = "t1bridge";
      RuntimeDirectoryMode = "0750";
      RuntimeDirectoryPreserve = "yes";
      UMask = "0007";
      Restart = "on-failure";
      RestartSec = 2;
      TimeoutStopSec = 10;
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      RestrictAddressFamilies = "AF_UNIX";
      RestrictSUIDSGID = true;
      LockPersonality = true;
      MemoryDenyWriteExecute = true;
      SystemCallArchitectures = "native";
    };
  };

  systemd.user.services.t1-touchbar = {
    description = "T1Bridge Touch Bar renderer launcher";
    after = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    wantedBy = [ "graphical-session.target" ];
    serviceConfig = {
      EnvironmentFile = "-/etc/t1bridge/diagnostics.conf";
      Type = "simple";
      ExecStart = "${t1bridge}/bin/t1-touchbar";
      UMask = "0077";
      NoNewPrivileges = true;
      Restart = "on-failure";
      RestartSec = 2;
    };
  };
}
