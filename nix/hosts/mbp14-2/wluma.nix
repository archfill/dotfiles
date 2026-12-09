{ ... }:

{
  # 画面とキーボードの明るさを環境光センサーに合わせて自動で変える (wluma)。
  # センサーはカメラ横のもので、T1 経由で hid_sensor_als が IIO デバイス (als) として出す。
  # 手動で明るさを変えると、その環境光での好みとして学習する。
  # 明るさは systemd-logind (D-Bus) 経由で変えるので、video グループや udev ルールは要らない
  services.wluma = {
    enable = true;
    settings = {
      als.iio = {
        path = "/sys/bus/iio/devices";
        # 区切りは wluma の既定 (0 / 20 / 80 / 250 / 500 / 800) より低めにする。
        # このセンサーは暗めの室内で 20 前後、覆うと 0〜2 を返すため、既定だと
        # どちらも night になり区別できない
        thresholds = {
          "0" = "night";
          "5" = "dark";
          "15" = "dim";
          "50" = "normal";
          "150" = "bright";
          "400" = "outdoors";
        };
      };
      output.backlight = [
        {
          name = "eDP-1";
          path = "/sys/class/backlight/acpi_video0";
          # 画面の内容は見ず、環境光だけで決める (画面の取り込みをしない)
          capturer = "none";
        }
      ];
      # キーボードのバックライトも同じ環境光で学習する。手動での調整は Touch Bar の
      # キーボード明るさボタン (Fn を押してメディア表示にしたとき) で行える
      keyboard = [
        {
          name = "keyboard-apple";
          path = "/sys/class/leds/spi::kbd_backlight";
        }
      ];
    };
  };
}
