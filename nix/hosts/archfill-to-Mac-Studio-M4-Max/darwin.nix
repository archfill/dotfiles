{ pkgs, ... }:

let
  asimov = pkgs.callPackage ../../pkgs/asimov { };
  tmPathExclusions = pkgs.callPackage ../../pkgs/tm-path-exclusions { };
  # フルディスクアクセスを与える専用の bash。root だけが書ける場所に置き、この daemon だけが
  # 使う (ほかのスクリプトに許可を広げない)。nix の bash (ad-hoc 署名、依存はシステムの
  # ライブラリだけ) の写し。macOS の /bin/bash は写すと署名の確認で起動できない。
  tmBash = "/usr/local/libexec/archfill/tm-bash";
in

# archfill-to-Mac-Studio-M4-Max の nix-darwin system 設定。
# 共通設定は modules/darwin-system.nix、ユーザー定義は flake.nix の
# mkDarwinHost で宣言する。ホスト固有の差分 (追加 cask 等) はここに書く。
{
  imports = [
    ../../modules/darwin-system.nix
  ];

  # このホストだけで使うアプリ (共通の taps / casks リストとマージされる)。
  # 作者配布の tap は非公式なので trusted = true が必要 (darwin-system.nix 参照)。
  homebrew.taps = [
    { name = "kot149/tap"; trusted = true; }
    { name = "incoai/tap"; trusted = true; }
  ];

  # CLI は Nix で管理する方針の例外。Splash (ローカル LLM サーバー、`muse-mac` から使う) は
  # nixpkgs に無く、作者の tap で配られている。宣言しないと cleanup で消される。
  homebrew.brews = [
    "incoai/tap/splash"
  ];

  homebrew.casks = [
    # 仮想マシン (Windows / macOS)。有料 (サブスクリプション)。
    # インストール後処理 (inittool) で sudo のパスワードを求められることがある
    "parallels"

    # Android エミュレータ (cask 名は bluestacks だが中身は BlueStacks Air、Apple Silicon 専用)。
    # pkg インストーラのため導入時に sudo のパスワードを求められることがある
    "bluestacks"

    # 周辺機器
    "logitech-g-hub"
    "logitune"
    "loupedeck"
    # ZMK キーボード (MONA2) の電池残量をメニューバーに表示。
    # 署名が無いため初回起動時に「このまま開く」の許可が必要
    "kot149/tap/zmk-battery-center"

    # Meta Quest をバーチャルディスプレイとして使う Mac 側アプリ。
    # cask 名・pkg 名は旧称 Remote Desktop のまま (bundle ID は com.meta.virtualdesktop)。
    # ヘッドセットと同じネットワーク (5/6GHz 推奨) で接続する
    "meta-quest-remote-desktop"

    # Google 公式の Gemini デスクトップアプリ (自動更新)。
    # cask "gemini" は MacPaw の重複ファイル削除ツールで別物
    "google-gemini"

    # ゲーム。本体の更新とゲームの管理は Steam 自身に任せる
    "steam"
    # ゲームストリーミングのクライアント (Sunshine 等が動く別マシンの画面を受信する)
    "moonlight"
  ];

  # Time Machine のパス除外 (SkipPaths) を、Storage の git 領域のビルド・依存ディレクトリに
  # 合わせて保つ (外付けでは asimov の除外 (xattr) が効かないため)。24h ごとに root で動く。
  # 外付けを読むのも tmutil addexclusion -p も root でもフルディスクアクセスが要るので、
  # 一度だけ手で「システム設定 → プライバシーとセキュリティ → フルディスクアクセス」に
  # ${tmBash} を足す。許可が無いあいだは何もしない (ログに error が出る)。
  launchd.daemons."tm-path-exclusions".serviceConfig = {
    Label = "com.archfill.tm-path-exclusions";
    ProgramArguments = [
      tmBash
      "${tmPathExclusions}/bin/tm-path-exclusions"
      "--sentinels"
      "${asimov}/share/asimov/sentinels.tsv"
      "/Volumes/Storage/archfill/git"
    ];
    EnvironmentVariables = {
      PATH = "/usr/bin:/bin:/usr/sbin:/sbin";
    };
    RunAtLoad = true;
    StartInterval = 86400;
    ProcessType = "Background";
    StandardOutPath = "/var/log/tm-path-exclusions.log";
    StandardErrorPath = "/var/log/tm-path-exclusions.log";
  };

  # 専用の bash を置く。ad-hoc 署名なので、中身が変わるとフルディスクアクセスの許可が外れる。
  # そのため一度置いたら入れ替えず、無いときか動かないときだけ置き直す (置き直したら許可も
  # 与え直す)。launchd が daemon を読み込む前に置かないと起動に失敗して 24h 後まで動かない
  # ので、preActivation (launchd の設定より前) で置く。
  system.activationScripts.preActivation.text = ''
    if ! ${tmBash} -c true 2>/dev/null; then
      echo "installing ${tmBash} (システム設定でフルディスクアクセスを与え直す)..." >&2
      install -d -o root -g wheel -m 755 "$(dirname ${tmBash})"
      install -o root -g wheel -m 755 ${pkgs.bash}/bin/bash ${tmBash}
    fi
  '';


  # daemon のログを macOS 標準の newsyslog で回す。1MB を超えたら圧縮して 3 世代残す。
  # launchd が開きっぱなしにしないので signal は要らない (N)。
  environment.etc."newsyslog.d/tm-path-exclusions.conf".text = ''
    # logfilename                    mode count size(KB) when flags
    /var/log/tm-path-exclusions.log  644  3     1024     *    NJ
  '';
}
