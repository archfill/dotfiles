{ config, lib, ... }:

{
  imports = [
    ../../modules/common.nix
    ../../modules/linux.nix
    ./niri.nix
    ./wluma.nix
  ];

  home.username = "archfill";
  home.homeDirectory = "/home/archfill";

  # 日本語入力の切替: Mac 風に 左 Cmd 単独押し = 英数 / 右 Cmd 単独押し = かな
  # fcitx5 は保存時に symlink を辿るので、GUI での変更も dotfiles 側に書き込まれる
  xdg.configFile."fcitx5/config".source =
    config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles/.config/fcitx5/config";

  # DMS の設定を一旦この端末だけ分ける (島型バーを試すため)。
  # 共通の .config/dms (modules/linux.nix) の代わりに .config/dms-mbp14-2 にリンクする
  xdg.configFile."dms".source = lib.mkForce
    (config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles/.config/dms-mbp14-2");

  # SSH の設定 (1Password SSH agent)。macOS 版 (.ssh/config) と同じく接続先は含めず、
  # ~/.ssh/config.d/private (1Password のセキュアノートが原本) を Include する
  home.file.".ssh/config".source =
    config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles/.ssh/config-mbp14-2";
}
