{ config, ... }:

{
  imports = [
    ../../modules/common.nix
    ../../modules/linux.nix
    ./wluma.nix
  ];

  home.username = "archfill";
  home.homeDirectory = "/home/archfill";

  # 日本語入力の切替: Mac 風に 左 Cmd 単独押し = 英数 / 右 Cmd 単独押し = かな
  # fcitx5 は保存時に symlink を辿るので、GUI での変更も dotfiles 側に書き込まれる
  xdg.configFile."fcitx5/config".source =
    config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles/.config/fcitx5/config";

  # SSH の設定 (1Password SSH agent)。macOS 版 (.ssh/config) と同じく接続先は含めず、
  # ~/.ssh/config.d/private (1Password のセキュアノートが原本) を Include する
  home.file.".ssh/config".source =
    config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles/.ssh/config-mbp14-2";
}
