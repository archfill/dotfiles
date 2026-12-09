{ pkgs, ... }:

# NVIDIA GPU を使うコンテナを rootless Podman で動かすための土台。2026-12-09 追加（XeStrata の試用で入れ、同様の構成を試すときのために残す）。
# - GPU は CDI でコンテナに渡す。nvidia-container-toolkit が起動時に CDI 仕様を /var/run/cdi に作る。
#   4070 だけを渡すときは --device nvidia.com/gpu=1（0 は llama-gemma が使う 1660 Ti）。
# - Docker（nixos-common.nix）とは共存させる。dockerCompat は既定の false のまま（docker コマンドを奪わない）。Docker 側にも CDI が有効になる。
# - home が 700 なので、--userns=keep-id はイメージの overlay を開けずに失敗する（crun: Permission denied）。--userns=host を使う。
{
  hardware.nvidia-container-toolkit.enable = true;

  virtualisation.podman.enable = true;

  environment.systemPackages = [ pkgs.podman-compose ];

  # コンテナに --group-add keep-groups でホストの GPU 用グループを持ち込むため。
  users.users.archfill.extraGroups = [ "render" "video" ];
}
