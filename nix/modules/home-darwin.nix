{ config, pkgs, ... }:

# home-manager の macOS 固有設定 (全 macOS ホスト共通)。
# nix-darwin システム設定の `modules/darwin-system.nix` とは別物。
# - modules/darwin-system.nix → nix-darwin system モジュール (homebrew 等)
# - 本ファイル                → home-manager の Darwin 固有 user 設定
# home.username / home.homeDirectory は nix-darwin の users.users から自動設定される。
let
  diskCleanup = pkgs.callPackage ../pkgs/disk-cleanup { };
in
{
  # system Rubyに依存せず、通常のshellと`flutter doctor`から利用する
  # iOS / Flutter開発ツール。
  home.packages = [
    pkgs.cocoapods
    # Docker CLI (compose / buildx プラグイン同梱)。エンジンは下の Colima
    pkgs.docker
  ];

  # コンテナランタイム。launchd でログイン時に default プロファイルを起動し、
  # docker context を colima に切り替える。VM の設定は colima の既定値
  # (macOS 13+ は vz + virtiofs) のまま。DOCKER_HOST は context を
  # 読まないツール (testcontainers 等) 向けに設定する。
  services.colima = {
    enable = true;
    profiles.default = {
      isActive = true;
      isService = true;
      setDockerHost = true;
      # colima は runtime の無い colima.yaml を「設定なし」とみなし、ホストで
      # mutableSettings を足しても既定値で起動する (v0.10.3 Config.Empty)。
      settings.runtime = "docker";
    };
  };

  # colima start -f は VM が launchd の外で動いていると "already running" で
  # 正常終了し、KeepAlive (SuccessfulExit=true) により 10 秒ごとに起動し直し
  # 続ける。switch などでエージェントだけ止まり VM が残ると起きるため、
  # 残った VM を止めてから前景で起動し、VM を常に launchd の管理下に置く。
  # 引数には home-manager が組み立てた `colima start default -f ...` が続く。
  launchd.agents.colima-default.config.ProgramArguments = pkgs.lib.mkBefore [
    "${pkgs.writeShellScript "colima-default-start" ''
      if "$1" status default >/dev/null 2>&1; then
        "$1" stop default
      fi
      exec "$@"
    ''}"
  ];

  # Hammerspoon は login item として /nix の mount 前に起動し得るため、
  # home.file では管理しない。modules/darwin-system.nix の MJConfigFile で
  # Data volume 上の dotfiles を直接参照させる。

  # lazygit は最新バージョン (PR #3989, 2025) で
  # ~/.config/lazygit/config.yml をデフォルトで読むようになったため、
  # common.nix の xdg.configFile."lazygit" のみで完結する。
  # ~/Library/Application Support/lazygit/ は古い既存ファイル
  # (state.yml 等) が残っている場合に lazygit が後方互換で
  # そちらを優先するため、移行時に当該ディレクトリを手動削除すること:
  #   rm -rf ~/Library/Application\ Support/lazygit

  # SSH の共通設定 (1Password SSH agent)。公開リポジトリのため
  # 接続先は含めず、~/.ssh/config.d/private (1Password のセキュアノートが原本) を
  # Include する。既存の ~/.ssh/config (通常ファイル) があると switch が止まるので、
  # 接続先を config.d/private に移してから削除する (bin/doctor.sh が検出する)。
  home.file.".ssh/config".source =
    config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles/.ssh/config";

  # Pi の ~/.pi/agent/auth.json に書く `!agent-auth read <NAME>` を PATH で解決させる。
  # Rovehelm などシェル関数を通らない起動も ~/.local/bin を探すため、絶対パスを書かずに済む。
  home.file.".local/bin/agent-auth".source =
    config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles/.local/bin/agent-auth";

  # 作り直せるキャッシュ (Docker の古い image / build cache、pnpm store、uv cache) を週 1 回
  # (日曜 12:00) 消す。眠っていたら起床時に走る。RunAtLoad は付けない (switch のたびに走らせない)。
  # colima・docker・pnpm・uv を PATH から探す。詳細は pkgs/disk-cleanup/disk-cleanup.sh。
  launchd.agents."disk-cleanup" = {
    enable = true;
    config = {
      Label = "com.archfill.disk-cleanup";
      ProgramArguments = [ "${diskCleanup}/bin/disk-cleanup" ];
      EnvironmentVariables = {
        PATH = "/etc/profiles/per-user/${config.home.username}/bin:/run/current-system/sw/bin:/usr/bin:/bin:/usr/sbin:/sbin";
        HOME = config.home.homeDirectory;
      };
      StartCalendarInterval = [
        {
          Weekday = 0;
          Hour = 12;
          Minute = 0;
        }
      ];
      ProcessType = "Background";
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/disk-cleanup.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/disk-cleanup.log";
    };
  };
}
