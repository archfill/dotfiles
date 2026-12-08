{ ... }:

{
  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/nvme0n1";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        root = {
          size = "100%";
          content = {
            type = "btrfs";
            extraArgs = [ "-f" ];
            subvolumes = let
              opts = [ "compress=zstd" "noatime" "ssd" "discard=async" ];
            in {
              "@root" = { mountpoint = "/"; mountOptions = opts; };
              "@home" = { mountpoint = "/home"; mountOptions = opts; };
              "@nix" = { mountpoint = "/nix"; mountOptions = opts; };
              "@log" = { mountpoint = "/var/log"; mountOptions = opts; };
              # ハイバネーション用 (メモリと同じ 16G)。既存の機体では subvolume とファイルを手で作った
              "@swap" = { mountpoint = "/.swapvol"; swap.swapfile.size = "16G"; };
            };
          };
        };
      };
    };
  };
}
