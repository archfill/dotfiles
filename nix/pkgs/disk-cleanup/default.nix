{ writeShellApplication, coreutils }:

# 内蔵ディスクに溜まる作り直せるキャッシュ (Docker / pnpm / uv) を掃除する。
# user の launchd agent (modules/home-darwin.nix) が週 1 回動かす。詳細は disk-cleanup.sh の先頭。
# timeout (coreutils) だけ同梱し、colima / docker / pnpm / uv は呼び出し側の PATH から探す。
writeShellApplication {
  name = "disk-cleanup";
  runtimeInputs = [ coreutils ];
  text = builtins.readFile ./disk-cleanup.sh;
}
