{ ... }:

{
  # 内蔵キーボードの CapsLock を「単独押し = Esc / 長押し = Ctrl」にする
  # (左右 Cmd の英数 / かなは fcitx5 側で設定しているので keyd では触らない)
  services.keyd = {
    enable = true;
    keyboards.internal = {
      # Apple SPI Keyboard (applespi) は vendor / product が 0000 で見える。外付けキーボードは対象外
      ids = [ "0000:0000" ];
      settings.main = {
        capslock = "overload(control, esc)";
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
