{ writeShellApplication }:

# Time Machine の SkipPaths (パス除外) を git 領域のビルド・依存ディレクトリに合わせて保つ。
# root の launchd daemon (hosts/*/darwin.nix) が専用の bash で動かす。詳細は
# tm-path-exclusions.sh の先頭。macOS 標準の find / tmutil / defaults / plutil を絶対パスで呼ぶ。
writeShellApplication {
  name = "tm-path-exclusions";
  text = builtins.readFile ./tm-path-exclusions.sh;
}
