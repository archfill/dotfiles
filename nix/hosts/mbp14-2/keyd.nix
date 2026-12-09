{ ... }:

{
  # 内蔵キーボードの CapsLock を「単独押し = Esc / 長押し = Ctrl」にする
  # (左右 Cmd の英数 / かなは fcitx5 側で設定しているので keyd では触らない)
  services.keyd = {
    enable = true;
    keyboards.internal = {
      # Apple SPI Keyboard (applespi) だけを対象にする。vendor / product が 0000 なので
      # 0000:0000 だけでは Touch Bar の仮想キーボード (T1Bridge) や BlueZ の機器まで
      # 掴んでしまう。末尾はキー数とデバイス名から keyd が計算する ID (keyd monitor で確認)
      ids = [ "0000:0000:1bf79592" ];
      settings.main = {
        capslock = "overload(control, esc)";
        # keyd は修飾キーを既定で左側に揃えて出す (右 Cmd も leftmeta になる) ため、
        # fcitx5 が左右の Cmd (Super_L / Super_R) で英数 / かなを分けられるよう右 Cmd はそのまま出す
        rightmeta = "rightmeta";
      };
    };
  };

  # keyd を通すとキー入力が keyd の仮想キーボードから来るため、内蔵キーボードとして
  # 扱わせないとタッチパッドの dwt (入力中の無効化) と組にならない
  environment.etc."libinput/local-overrides.quirks".text = ''

    [keyd virtual keyboard]
    MatchUdevType=keyboard
    MatchName=keyd*keyboard
    AttrKeyboardIntegration=internal
  '';
}
