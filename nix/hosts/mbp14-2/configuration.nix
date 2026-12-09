{ inputs, lib, pkgs, ... }:

{
  imports = [
    ../../modules/nixos-common.nix
    ../../modules/desktop/dms.nix
    ../../modules/desktop/niri.nix
    ../../modules/desktop/ghostty.nix
    ../../modules/desktop/1password.nix
    ./hardware.nix
    ./disko.nix
    ./t1bridge.nix
    ./touchid.nix
    ./audio.nix
    ./keyd.nix
    ./battery.nix
    inputs.disko.nixosModules.disko
    inputs.nixos-hardware.nixosModules.apple-macbook-pro-14-1
  ];

  services.displayManager.defaultSession = "niri";

  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 10;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.kernelPackages = pkgs.linuxPackages_latest;

  networking.hostName = "mbp14-2";

  # IP は DHCP のまま、mbp14-2.local で引けるようにする
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
    settings.publish = {
      disable-publishing = false;
      publish-addresses = true;
    };
  };

  # Broadcom / FaceTime カメラのファームウェア用
  nixpkgs.config.allowUnfree = true;

  # Wayland ネイティブ + Intel VA-API 動画ハードウェアデコード + Wayland IME
  environment.systemPackages = [
    (pkgs.google-chrome.override {
      commandLineArgs = [
        "--ozone-platform=wayland"
        "--enable-wayland-ime=true"
        "--enable-features=AcceleratedVideoDecodeLinuxGL,AcceleratedVideoDecodeLinuxZeroCopyGL,AcceleratedVideoEncoder"
      ];
    })
  ];

  # 電源まわり。GNOME 由来の power-profiles-daemon は tlp と競合するので止める。
  # 待機時の wakeup を減らすため、Docker はソケット起動にし ModemManager は無効化する
  powerManagement.enable = true;
  services.thermald.enable = true;
  services.tlp.enable = true;
  services.power-profiles-daemon.enable = false;
  virtualisation.docker.enableOnBoot = false;
  networking.modemmanager.enable = lib.mkForce false;

  # 内蔵 SSD (Apple NVMe 106b:2003)・Thunderbolt 3 (Alpine Ridge JHL6540 + 親 Root Port)・
  # 内蔵 Wi-Fi (BCM43602 + 親 Root Port) は D3cold から戻れず応答しなくなるため、D3cold を使わせない
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x106b", ATTR{device}=="0x2003", ATTR{d3cold_allowed}="0"
    ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x8086", ATTR{device}=="0x9d14|0x9d18|0x9d1b|0x1578|0x15d3|0x15d2|0x15d4", ATTR{d3cold_allowed}="0"
    ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x14e4", ATTR{device}=="0x43ba", ATTR{d3cold_allowed}="0"
  '';

  # USB xHCI / PCIe Root Port からの誤復帰 (GPE 0x6D / PME) を防ぐため wakeup を無効化する
  # (蓋の開閉 LID0・内蔵キーボード SPIT・電源ボタンは有効のまま)
  systemd.tmpfiles.rules = [
    "w /sys/bus/pci/devices/0000:00:14.0/power/wakeup - - - - disabled"
    "w /sys/bus/pci/devices/0000:00:1c.0/power/wakeup - - - - disabled"
    "w /sys/bus/pci/devices/0000:00:1c.4/power/wakeup - - - - disabled"
    "w /sys/bus/pci/devices/0000:00:1d.0/power/wakeup - - - - disabled"
    "w /sys/bus/pci/devices/0000:00:1d.3/power/wakeup - - - - disabled"
    "w /sys/bus/pci/devices/0000:02:00.0/power/wakeup - - - - disabled"
    "w /sys/bus/pci/devices/0000:05:00.0/power/wakeup - - - - disabled"
    "w /sys/bus/pci/devices/0000:06:00.0/power/wakeup - - - - disabled"
    "w /sys/bus/pci/devices/0000:7b:00.0/power/wakeup - - - - disabled"
    "w /sys/bus/pci/devices/0000:7c:00.0/power/wakeup - - - - disabled"
  ];

  # 通常スリープは s2idle を使い、一定時間経過後にハイバネーションへ自動移行する (suspend-then-hibernate)。
  # - S3 (deep) は Apple EFI が Thunderbolt 3 の電源レールを切るため使わない
  # - s2idle でも thunderbolt ドライバの tb_lc_set_sleep() が Alpine Ridge を落としてしまうため、
  #   スリープ前に thunderbolt を外し、復帰後に戻す
  boot.resumeDevice = "/dev/disk/by-uuid/34fc1f19-63ca-4f1d-a21d-95046d461b32";
  # btrfs inspect-internal map-swapfile -r /.swapvol/swapfile の値
  # Apple の ACPI FADT が ASPM を抑止して PC6〜PC10 に入れないため、pcie_aspm=force で強制有効化する
  boot.kernelParams = [
    "mem_sleep_default=s2idle"
    "pcie_aspm=force"
    "pcie_aspm.policy=powersupersave"
    "resume_offset=4465920"
  ];
  systemd.sleep.settings.Sleep = {
    MemorySleepMode = "s2idle";
    # イメージを書いたあとは ACPI S4 ではなく普通の電源断で切る (Thunderbolt を起動時と同じ流れで戻すため)
    HibernateMode = "shutdown";
    HibernateDelaySec = "30m";
  };
  powerManagement.powerDownCommands = ''
    ${pkgs.kmod}/bin/modprobe -r thunderbolt || true
  '';
  powerManagement.resumeCommands = ''
    ${pkgs.kmod}/bin/modprobe thunderbolt || true
  '';
  # 内蔵 Wi-Fi (BCM43602, brcmfmac) はハイバネーション前の freeze で -EIO を返して止めてしまうため
  # ハイバネーション移行時だけ外す。s2idle で外して再ロードすると 5GHz が status_code=16 で
  # 繋がらなくなるため、s2idle (SYSTEMD_SLEEP_ACTION=suspend) では触らない
  environment.etc."systemd/system-sleep/brcmfmac-hibernate" = {
    mode = "0755";
    text = ''
      #!${pkgs.runtimeShell}
      action="''${SYSTEMD_SLEEP_ACTION:-$2}"
      if [ "$action" != "hibernate" ]; then
        exit 0
      fi
      case "$1" in
        pre)
          ${pkgs.kmod}/bin/modprobe -r brcmfmac_wcc brcmfmac || true
          ;;
        post)
          ${pkgs.kmod}/bin/modprobe brcmfmac || true
          ;;
      esac
    '';
  };
  services.logind.settings.Login = {
    HandleLidSwitch = "suspend-then-hibernate";
    HandleLidSwitchExternalPower = "suspend-then-hibernate";
    HandleSuspendKey = "suspend-then-hibernate";
  };
  # ログイン画面 (GDM) の放置時はハイバネーションにする
  programs.dconf.profiles.gdm.databases = [
    {
      settings."org/gnome/settings-daemon/plugins/power" = {
        sleep-inactive-ac-type = "hibernate";
        sleep-inactive-battery-type = "hibernate";
      };
    }
  ];

  hardware.graphics = {
    enable = true;
    extraPackages = [ pkgs.intel-media-driver ];
  };

  # USB Wi-Fi (Realtek 8821CU) は最初 CD/ディスク (0bda:1a2b) として見えるので、Wi-Fi (0bda:c811) に切り替える
  hardware.usb-modeswitch.enable = true;

  # 内蔵 Wi-Fi (BCM43602, 14e4:43ba) の nvram は再配布を避けるためこの公開 repo には含めない
  # 非公開の別管理とし、実機の /lib/firmware/brcm/brcmfmac43602-pcie.txt に配置する
  # (firmware_class.path に無いファイルはカーネルが自動で /lib/firmware にフォールバックする)

  # 内蔵 Wi-Fi のファームウェアによる自動ローミングを止める (接続が途切れにくくなる)。
  # ローミングは wpa_supplicant (NetworkManager) 側に任せる
  boot.extraModprobeConfig = ''
    options brcmfmac roamoff=1
  '';

  # DMS が evdev で Caps Lock / Num Lock を読む (OSD・ロック画面の Caps Lock 警告) ため。
  # input グループは全キー入力を読めるので、このホストだけに付ける
  users.users.archfill.extraGroups = [ "input" ];

  # BlueZ の試験的機能を有効にして、ヘッドホン等の電池残量を取得できるようにする
  hardware.bluetooth.settings.General.Experimental = true;

  zramSwap.enable = true;

  # ストアが膨らみすぎないように
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  nix.settings.auto-optimise-store = true;

  system.stateVersion = "26.05";
}
