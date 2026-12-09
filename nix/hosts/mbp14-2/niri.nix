{ config, lib, ... }:

{
  # niri の設定は共通 (.config/niri) だが、DMS が書き出す dms/*.kdl はこの端末用に分ける
  # (DMS の settings.json を分けたため、角の丸みなどが共通の kdl と食い違う)。
  # ~/.config/niri を丸ごとリンクするのをやめ、dms 以外は共通のファイルを 1 つずつ、
  # dms は .config/niri-mbp14-2/dms にリンクする (その中の binds.kdl は共通への symlink)
  xdg.configFile = {
    "niri".enable = lib.mkForce false;
    "niri/dms".source = config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles/.config/niri-mbp14-2/dms";
  } // lib.mapAttrs' (name: _: lib.nameValuePair "niri/${name}" {
    source = config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles/.config/niri/${name}";
  }) (lib.filterAttrs (name: _: name != "dms") (builtins.readDir ../../../.config/niri));
}
