{ writeShellApplication }:

# Mac の Splash（Muse Glimmer 1.5、localllm リポジトリ）を start / stop / status / logs / open / hermes で操作する。
# 詳細は muse-mac.sh の先頭。
writeShellApplication {
  name = "muse-mac";
  text = builtins.readFile ./muse-mac.sh;
}
