{ config, lib, pkgs, ... }:

let
  asimov = pkgs.callPackage ../../pkgs/asimov { };
  strataMac = pkgs.callPackage ../../pkgs/strata-mac { };
  museMac = pkgs.callPackage ../../pkgs/muse-mac { };
  xsh = pkgs.callPackage ../../pkgs/xsh { };
in

# archfill-to-Mac-Studio-M4-Max の home-manager エントリ。
# home.username / home.homeDirectory は nix-darwin の users.users から
# home-manager が自動設定する (flake.nix の mkDarwinHost で宣言)。
{
  imports = [
    ../../modules/common.nix
    ../../modules/home-darwin.nix
  ];

  home.packages = [
    # Time Machine から外付けの git リポジトリ内のビルド成果物
    # (node_modules / target / .venv 等) を除外する。
    asimov

    # X (Twitter) を Cookie 認証で読む CLI。ログインは `xsh auth login --browser chrome`。
    xsh

    # ─── ローカル LLM ─────────────────────────────────────────────
    # llama.cpp (Metal 有効)。llama-server / llama-cli 等を提供する。
    # サーバーは常駐させず必要時に手動起動する。
    pkgs.llama-cpp
    # mlx-lm は Nix では入れない: nixpkgs の mlx は Metal なし (MLX_BUILD_METAL=false,
    # Metal コンパイラが非 OSS のため) で CPU 専用になる。Metal 付きの PyPI wheel を
    # `uv tool install mlx-lm` で入れる (更新は `uv tool upgrade mlx-lm`)。
    # strata-metal (Qwen4 GSQ-RCO IQ3_XXS、:10101) を `strata-mac start|stop|status|open|logs` で
    # 操作する。実体は ~/git/localllm の ops/strata-metal/run.sh。自動起動はしない。
    strataMac
    # Splash (Muse Glimmer 1.5、:8000) を `muse-mac start|stop|status|logs|open|hermes` で操作する。
    # 実体は ~/git/localllm の ops/splash/run.sh。Splash 本体は `brew install incoai/tap/splash`。
    # 自動起動はしない。
    museMac
  ];

  # HF のモデル置き場は USB の外付け SSD (Archive、常時接続が前提。未マウント時に
  # 書き込むと /Volumes 配下に実ディレクトリが作られる)。llama.cpp の `-hf` も
  # LLAMA_CACHE 未設定時は $HF_HOME/hub (HF Hub キャッシュ形式) に保存するため共用する。
  # 手動で置く GGUF は /Volumes/Storage/archfill/Models/gguf を `-m` で指定する。
  home.sessionVariables = {
    HF_HOME = "/Volumes/Archive/Models/huggingface";
  };

  # ~/git は外付けへの symlink のため、ホームだけ共有する colima の既定では
  # リポジトリを bind mount できない。外付けも VM に共有する。
  # mounts を書くと既定 (ホーム) が置き換わるのでホームも並べる。
  # mutableSettings: colima が書き出した colima.yaml にこの差分だけ上書きする。
  services.colima.profiles.default = {
    # ログイン時には起動しない。コンテナを使わない間も空の VM が常駐するため (2026-12-25)。
    # 使うときは `colima start default`、止めるときは `colima stop default`。
    # CI 用の `ci` は doze が別に起動・停止する。
    isService = lib.mkForce false;
    mutableSettings = true;
    settings.mounts = [
      { location = config.home.homeDirectory; writable = true; }
      { location = "/Volumes/Storage"; writable = true; }
    ];
  };

  xdg.configFile."asimov/config".source =
    config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles/.config/asimov/config";

  # upstream の com.stevegrunwell.asimov と衝突しない Label で 24h ごとに実行する。
  # mdfind / tmutil / BSD stat 等の macOS 標準コマンドを使うため PATH を明示する
  # (パッケージ側は `asimov doctor` の誤検知を避けるため wrapProgram で包まない)。
  launchd.agents."asimov" = {
    enable = true;
    config = {
      Label = "com.archfill.asimov";
      ProgramArguments = [
        "${asimov}/bin/asimov"
        "--quiet"
      ];
      EnvironmentVariables = {
        PATH = "/usr/bin:/bin:/usr/sbin:/sbin";
      };
      RunAtLoad = true;
      StartInterval = 86400;
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/asimov.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/asimov.err.log";
    };
  };

  # doze: Forgejo の待ちの job (label mac-arm64) を見て、あるときだけ Colima の `ci` の VM を
  # 起こして 1 job ずつ流す常駐 (archfill/doze)。本体は `cargo install` で ~/.cargo/bin に置く。
  # 設定は ~/.config/doze/config.toml、Forgejo の token は Keychain (service doze)。
  # colima・docker・caffeinate・security を PATH から探す。
  launchd.agents."doze" = {
    enable = true;
    config = {
      Label = "com.archfill.doze";
      ProgramArguments = [
        "${config.home.homeDirectory}/.cargo/bin/doze"
        "run"
      ];
      EnvironmentVariables = {
        PATH = "/etc/profiles/per-user/${config.home.username}/bin:/run/current-system/sw/bin:/usr/bin:/bin:/usr/sbin:/sbin";
        HOME = config.home.homeDirectory;
      };
      RunAtLoad = true;
      KeepAlive = true;
      ProcessType = "Background";
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/doze.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/doze.log";
    };
  };
}
