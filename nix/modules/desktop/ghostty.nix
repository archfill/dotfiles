{ pkgs, ... }:

let
  # fcitx5 の Wayland IME で日本語入力するため、GTK_IM_MODULE を外して起動する ghostty。
  # ランチャー / D-Bus 起動でも回避策が効くよう、desktop entry と D-Bus service もラッパーに向ける。
  ghosttyFcitxWorkaround = pkgs.runCommand "ghostty-fcitx-workaround" {
    name = "ghostty-fcitx-workaround";
    nativeBuildInputs = [ pkgs.makeWrapper ];
    meta = pkgs.ghostty.meta;
  } ''
    cp -a --no-preserve=mode,ownership ${pkgs.ghostty}/. $out/
    chmod -R u+w $out
    chmod +x $out/bin/ghostty

    wrapProgram $out/bin/ghostty --unset GTK_IM_MODULE

    ghostty_desktop_entry="$out/share/applications/com.mitchellh.ghostty.desktop"
    ghostty_dbus_service="$out/share/dbus-1/services/com.mitchellh.ghostty.service"
    for ghostty_entry in "$ghostty_desktop_entry" "$ghostty_dbus_service"; do
      substituteInPlace "$ghostty_entry" \
        --replace-quiet "${pkgs.ghostty}/bin/ghostty" "$out/bin/ghostty" \
        --replace-quiet 'TryExec=ghostty' "TryExec=$out/bin/ghostty" \
        --replace-quiet 'Exec=ghostty' "Exec=$out/bin/ghostty"
    done
    for ghostty_entry in "$ghostty_desktop_entry" "$ghostty_dbus_service"; do
      if ! ${pkgs.gnugrep}/bin/grep -qF "$out/bin/ghostty" "$ghostty_entry"; then
        echo "ghostty-fcitx-workaround: wrapper path missing from $ghostty_entry" >&2
        exit 1
      fi
    done
  '';
in
{
  environment.systemPackages = [ ghosttyFcitxWorkaround ];
}
