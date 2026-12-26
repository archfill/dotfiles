# Strata (Qwen3.8-Flash-Next) のローカル LLM サーバーを常駐させる systemd システムサービスと、切替ダッシュボード。
#
# 起動の中身（引数・環境変数・Tailscale IP の待機・API キー）は github.com/archfill/localllm の
# ops/strata/run-server.sh、ダッシュボードは同リポジトリの ops/strata-switch にある。ここは unit と polkit の定義だけを持つ。
# リポジトリは /home/archfill/git/strata に置く前提。元の例とその説明は hosts/archfill-nixos/nixos-strata.nix.example。
#
# - strata-gyro_m: 手動（wantedBy なし。2026-12-22〜26 は起動時の既定。Qwen4 は報告に中国語が混ざるため。2026-12-10〜21 は qwen4_gsqpar、2026-12-09 は qwen4_gsq（512K）、2026-12-07〜08 は qwen4_abl、2026-12-06 は qwen4_mlfix、2026-11-15〜12-05 は gyro_m、2026-10-24〜11-15 は gyro_m_abl）。strata-qwen4_gsqpar: 手動（wantedBy なし。qwen4_gsqpar は GSQ-RCO IQ3_XXS の並列版（256K・"parallel": 2）。2026-11-15 に iq2_xs、2026-12-08 に iq3_s、2026-12-22 に qwen4_mlfix・qwen4_abl・qwen4_gsq を廃止）。strata-* は互いに conflicts。
# - strata-nemochonk: 起動時に自動で立ち上がる（既定。2026-12-27 から。NemoChonk-Nano-95B）。
# - strata-switch: モデル切替ダッシュボード。Tailscale IP:8081。起動時に自動で立ち上がる（2026-12-06 から。Qwen4 の 2 つが加わり切替が増えたため。2026-10-20〜12-05 は手動）。事前に `bash ops/strata-switch/build.sh` で build/strata-switch/bin/strata-switch を作る。
#   systemctl の start/stop は下の polkit ルール（strata-gyro_m / qwen4_gsqpar / nemochonk の start・stop のみ）で許可する。
# - 確認: `systemctl status strata-gyro_m` / `systemctl status strata-switch` / `journalctl -u strata-gyro_m -f`。
# - 前提: /mnt/models のマウントは ./hardware.nix、API キーは /mnt/models/qwen-work/strata.env（STRATA_API_KEY=...、権限600、git 管理外）。
{ config, lib, pkgs, ... }:

let
  repo = "/home/archfill/git/strata";
  sizes = [ "gyro_m" "qwen4_gsqpar" "nemochonk" ];
  limits = { gyro_m = "57G"; qwen4_gsqpar = "61G"; nemochonk = "57G"; };
  mkService = size: {
    description = "Strata ${if size == "nemochonk" then "NemoChonk-Nano-95B" else if lib.hasPrefix "qwen4" size then "Qwen4-35B-A3B" else "Qwen3.8-Flash-Next"} ${size} (OpenAI/Anthropic API on Tailscale)";
    wantedBy = lib.optional (size == "nemochonk") "multi-user.target";
    conflicts = map (s: "strata-${s}.service") (lib.filter (s: s != size) sizes);
    after = [ "network-online.target" "tailscaled.service" ];
    wants = [ "network-online.target" "tailscaled.service" ];
    unitConfig.RequiresMountsFor = [ "/mnt/models" repo ];
    # run-server.sh が使うコマンド（ip, grep, sleep, cat）
    path = [ pkgs.iproute2 pkgs.coreutils pkgs.gnugrep ];
    serviceConfig = {
      User = "archfill";
      Group = "users";
      EnvironmentFile = "/mnt/models/qwen-work/strata.env";   # STRATA_API_KEY=... の1行（git 管理外、権限600）
      ExecStart = "${pkgs.bash}/bin/bash ${repo}/ops/strata/run-server.sh ${size}";
      MemoryMax = limits.${size};
      MemorySwapMax = 0;
      # デスクトップと同居しスワップが無いため、メモリ逼迫時の OOM キラーの優先度。有効化は判断次第（既定は 0）。
      # Strata は 45〜59GB と最大のプロセスなので、既定でもまず狙われやすい。
      #   -500: Strata を守る（代わりにブラウザなどデスクトップ側が落ちる）
      #   +500: Strata を先に落とす（デスクトップを守る）
      # OOMScoreAdjust = -500;
      Restart = "on-failure";
      RestartSec = 30;
      TimeoutStartSec = 900;
      TimeoutStopSec = 60;
      # 停止の SIGTERM は server.py にだけ送り、エンジンは server.py に止めさせる。既定の control-group だとエンジンが
      # 先に落ち、server.py が閉じるパイプで BrokenPipeError になって exit 1（unit が failed、切替画面に「失敗」）になる。
      # 残ったプロセスは TimeoutStopSec 後に SIGKILL。
      KillMode = "mixed";
      # StandardOutput / StandardError は既定（journald）
    };
  };
in
{
  systemd.services = lib.listToAttrs (map
    (size: lib.nameValuePair "strata-${size}" (mkService size))
    sizes) // {
    # モデル切替ダッシュボード（ops/strata-switch）。Tailscale IP:8081 で待ち受ける。
    strata-switch = {
      description = "Strata model switch dashboard";
      # 起動時に自動で立ち上げる（2026-12-06。Qwen4 の 2 つが加わり切替が増えたため。2026-10-20〜12-05 は手動）
      wantedBy = [ "multi-user.target" ];
      after = [ "network-online.target" "tailscaled.service" ];
      wants = [ "network-online.target" "tailscaled.service" ];
      unitConfig = {
        RequiresMountsFor = [ "/mnt/models" repo ];
        StartLimitIntervalSec = 0;   # IP が付くまで bind 失敗を無制限に再試行する
      };
      path = [ pkgs.systemd ];   # systemctl
      serviceConfig = {
        User = "archfill";
        Group = "users";
        EnvironmentFile = "/mnt/models/qwen-work/strata.env";   # STRATA_API_KEY（切替 API の認証にも使う）
        ExecStart = "${repo}/build/strata-switch/bin/strata-switch";
        Restart = "on-failure";   # Tailscale IP が付く前の bind 失敗はここで再試行して待つ
        RestartSec = 5;
        MemoryMax = "256M";
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = "read-only";
        PrivateTmp = true;
        ProtectKernelTunables = true;
      };
    };
    # Gemma 4 E4B（llama.cpp の llama-server、GTX 1660 Ti）。Tailscale IP:8082。Strata とは別プロバイダーで同時に動く。
    # 起動の中身は同リポジトリの ops/llama-cpp/run-server.sh と hosts/archfill-nixos/llama-cpp/gemma.env。
    # 事前に ops/llama-cpp/README.md の手順で build/llama-cpp/bin/llama-server-pascal-ptx を作る。API キーは /mnt/models/qwen-work/api-key。
    llama-gemma = {
      description = "llama.cpp Gemma 4 E4B on GTX 1660 Ti (OpenAI/Anthropic API on Tailscale)";
      wantedBy = [ "multi-user.target" ];
      after = [ "network-online.target" "tailscaled.service" ];
      wants = [ "network-online.target" "tailscaled.service" ];
      unitConfig.RequiresMountsFor = [ "/mnt/models" repo ];
      # run-server.sh が使うコマンド（ip, grep, sleep, cat, uname）
      path = [ pkgs.iproute2 pkgs.coreutils pkgs.gnugrep ];
      environment = {
        # Pascal 経路のビルドは PTX のみで、初回起動時にドライバが JIT する（約 35 秒）。結果を残して 2 回目以降を速くする
        CUDA_CACHE_PATH = "/home/archfill/.nv/ComputeCache";
        CUDA_CACHE_MAXSIZE = "1073741824";
      };
      serviceConfig = {
        User = "archfill";
        Group = "users";
        ExecStart = "${pkgs.bash}/bin/bash ${repo}/ops/llama-cpp/run-server.sh gemma";
        MemoryMax = "8G";
        MemorySwapMax = 0;
        Restart = "on-failure";   # 1660 Ti の VRAM は残り約 400MB（ctx 131072）。確保に失敗したら再試行する
        RestartSec = 30;
        TimeoutStopSec = 30;
      };
    };
  };

  # strata-switch（archfill）が sudo なしで strata-* を start/stop できるようにする。他の unit・verb は許可しない。
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (subject.user == "archfill" &&
          action.id == "org.freedesktop.systemd1.manage-units" &&
          /^strata-(gyro_m|qwen4_gsqpar|nemochonk)\.service$/.test(action.lookup("unit")) &&
          (action.lookup("verb") == "start" || action.lookup("verb") == "stop")) {
        return polkit.Result.YES;
      }
    });
  '';
}
