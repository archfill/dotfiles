{ writeShellApplication }:

# Mac の strata-metal（localllm リポジトリ）を start / stop / status / open / logs で操作する。
# 詳細は strata-mac.sh の先頭。
writeShellApplication {
  name = "strata-mac";
  text = builtins.readFile ./strata-mac.sh;
}
