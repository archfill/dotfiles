{ config, inputs, pkgs, ... }:

# home-manager の Linux 共通設定。
# ホスト固有 (home.username / homeDirectory / GUI 環境) は
# nix/hosts/<host>.nix で個別宣言する想定。
#
# 用途:
# - Arch / Ubuntu / WSL 上の standalone home-manager
# - NixOS の home-manager モジュール経由 (homeManager.users.<user>)
#
# 共通の home-manager 設定はすべて nix/modules/common.nix に置き、
# Linux 固有の GUI パッケージや Wayland / X11 連携をここに集約する。
{
  home.packages = with pkgs; [
    # OpenAI 公式 ChatGPT Linux デスクトップアプリ。
    inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.chatgpt

    # Anthropic 公式 Claude Desktop Linux アプリ (beta)。
    inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.claude-desktop

    cliphist
    curl
    ffmpeg
    ffmpegthumbnailer
    gettext
    imagemagick
    less
    libsecret
    matugen
    mpv
    p7zip
    poppler-utils
    rofi
    sqlite
    unzip
    wl-clipboard
    zoxide
  ];

  xdg.configFile."hypr".source =
    config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles/.config/hypr";

  xdg.configFile."niri".source =
    config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles/.config/niri";

  # DMS は settings.json を GUI から書き換えるので、rename 保存でも
  # 壊れないようにディレクトリごとリンクする (生成物は .gitignore で除外)。
  xdg.configFile."dms".source =
    config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles/.config/dms";

  xdg.configFile."rofi".source =
    config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles/.config/rofi";

  xdg.configFile."matugen".source =
    config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles/.config/matugen";

  xdg.dataFile."icons/hicolor/scalable/apps/input-keyboard.svg".source =
    "${pkgs.gnome-control-center}/share/icons/hicolor/scalable/apps/org.gnome.Settings-keyboard-symbolic.svg";

  xdg.dataFile."icons/hicolor/scalable/apps/input-keyboard-symbolic.svg".source =
    "${pkgs.gnome-control-center}/share/icons/hicolor/scalable/apps/org.gnome.Settings-keyboard-symbolic.svg";

  xdg.dataFile."icons/hicolor/scalable/apps/applications-system.svg".source =
    "${pkgs.gnome-control-center}/share/icons/hicolor/scalable/apps/org.gnome.Settings-applications-symbolic.svg";

  xdg.dataFile."icons/hicolor/scalable/apps/preferences-system-network.svg".source =
    "${pkgs.gnome-control-center}/share/icons/hicolor/scalable/apps/org.gnome.Settings-network-symbolic.svg";

  xdg.dataFile."icons/hicolor/scalable/actions/application-exit.svg".source =
    "${pkgs.adwaita-icon-theme}/share/icons/Adwaita/symbolic/actions/application-exit-symbolic.svg";

  xdg.dataFile."icons/hicolor/scalable/actions/view-refresh.svg".source =
    "${pkgs.adwaita-icon-theme}/share/icons/Adwaita/symbolic/actions/view-refresh-symbolic.svg";

  # Linux でもフォント認識を有効化 (macOS 側と同じく fonts.fontconfig は
  # nix/modules/common.nix で enable 済みなので追記不要)。

  # Pi の ~/.pi/agent/auth.json に書く `!agent-auth read <NAME>` を PATH で解決させる。
  # Rovehelm などシェル関数を通らない起動も ~/.local/bin を探すため、絶対パスを書かずに済む。
  home.file.".local/bin/agent-auth".source =
    config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles/.local/bin/agent-auth";
}
