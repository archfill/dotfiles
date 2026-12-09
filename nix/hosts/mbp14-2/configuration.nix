{ inputs, pkgs, ... }:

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

  # SSH 越しのリモートリビルド用
  security.sudo.extraRules = [
    {
      users = [ "archfill" ];
      commands = [
        {
          command = "ALL";
          options = [ "NOPASSWD" ];
        }
      ];
    }
  ];

  # Broadcom / FaceTime カメラのファームウェア用
  nixpkgs.config.allowUnfree = true;

  # Wayland ネイティブで動かし、fcitx5 の日本語入力を Wayland IME 経由で通す
  environment.systemPackages = [
    (pkgs.google-chrome.override {
      commandLineArgs = [
        "--ozone-platform=wayland"
        "--enable-wayland-ime=true"
      ];
    })
  ];

  # 電源まわり。GNOME 由来の power-profiles-daemon は tlp と競合するので止める
  powerManagement.enable = true;
  services.thermald.enable = true;
  services.tlp.enable = true;
  services.power-profiles-daemon.enable = false;

  # 内蔵 SSD (Apple NVMe 106b:2003) は D3cold から戻れず応答しなくなるため、D3cold を使わせない
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x106b", ATTR{device}=="0x2003", ATTR{d3cold_allowed}="0"
  '';

  # スリープ (S3 / s2idle) から戻ると Thunderbolt 3 (Alpine Ridge) の電源が戻らず、
  # USB-C の先の機器がすべて消える。スリープは使わずハイバネーションにする
  boot.resumeDevice = "/dev/disk/by-uuid/34fc1f19-63ca-4f1d-a21d-95046d461b32";
  # btrfs inspect-internal map-swapfile -r /.swapvol/swapfile の値
  boot.kernelParams = [ "resume_offset=4465920" ];
  systemd.targets = {
    suspend.enable = false;
    hybrid-sleep.enable = false;
    suspend-then-hibernate.enable = false;
  };
  # イメージを書いたあとは ACPI S4 ではなく普通の電源断で切る (Thunderbolt を起動時と同じ流れで戻すため)
  systemd.sleep.settings.Sleep.HibernateMode = "shutdown";
  # 内蔵 Wi-Fi (BCM43602, brcmfmac) はハイバネーション前の freeze で -EIO を返して止めてしまうため、外してから眠る
  powerManagement.powerDownCommands = "${pkgs.kmod}/bin/modprobe -r brcmfmac_wcc brcmfmac";
  powerManagement.resumeCommands = "${pkgs.kmod}/bin/modprobe brcmfmac";
  services.logind.settings.Login = {
    HandleLidSwitch = "hibernate";
    HandleLidSwitchExternalPower = "hibernate";
    HandleSuspendKey = "hibernate";
  };
  # ログイン画面 (GDM) の放置時もハイバネーションにする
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
