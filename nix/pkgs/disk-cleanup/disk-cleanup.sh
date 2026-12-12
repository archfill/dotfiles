# 内蔵ディスクに溜まる作り直せるキャッシュを消す。データを失う操作はしない。
# writeShellApplication の text として使う (shebang と set -euo pipefail は向こうが付ける)。
#
# user の launchd agent (modules/home-darwin.nix) が週 1 回動かす前提。
# 各手順は失敗しても次へ進み、最後まで exit 0 で終わる (コマンドが無い・VM が止まっている
# ときは skip)。
#
#   1. Docker (colima default): 1 週間より古い未使用の image と build cache を消す。
#      ボリュームとコンテナは DB などのデータを含むため消さない (system prune / --volumes は使わない)。
#      そのあと VM 内で fstrim し、ディスクイメージの空きをホストに返す。
#   2. pnpm: どのプロジェクトからも参照されない store のパッケージを消す。
#   3. uv: キャッシュを消す。重いので 28 日に 1 回だけ (スタンプで管理)。
#      --force は付けない。実行中の uv / uvx の環境を壊さないよう、uv の in-use check に任せる。

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*"
}

# 失敗しても止めず、結果をログに残す。
step() {
  local name="$1"
  shift
  log "start: $name"
  if "$@"; then
    log "done: $name"
  else
    log "failed (continue): $name (exit $?)"
  fi
}

# ─── 1. Docker (colima default) ───────────────────────────────────
docker_cleanup() {
  # context に頼らず、default プロファイルの socket を直接指す
  export DOCKER_HOST="unix://$HOME/.colima/default/docker.sock"
  step "docker image prune" docker image prune -a -f --filter until=168h
  step "docker builder prune" docker builder prune -a -f --filter until=168h
  step "colima fstrim" colima ssh -p default -- sudo fstrim -a
}

if command -v colima >/dev/null 2>&1 && command -v docker >/dev/null 2>&1; then
  if colima status default >/dev/null 2>&1; then
    docker_cleanup
  else
    log "skip: colima default is not running"
  fi
else
  log "skip: colima or docker not found"
fi

# ─── 2. pnpm ──────────────────────────────────────────────────────
if command -v pnpm >/dev/null 2>&1; then
  step "pnpm store prune" pnpm store prune
else
  log "skip: pnpm not found"
fi

# ─── 3. uv ────────────────────────────────────────────────────────
uv_stamp="${XDG_STATE_HOME:-$HOME/.local/state}/disk-cleanup/uv-clean"

uv_cleanup() {
  timeout 600 uv cache clean || return 1
  mkdir -p "$(dirname "$uv_stamp")"
  touch "$uv_stamp"
}

if command -v uv >/dev/null 2>&1; then
  # スタンプが無いか 28 日より古いときだけ。失敗・timeout は次回に回す
  if [ ! -e "$uv_stamp" ] || [ -n "$(find "$uv_stamp" -mtime +28 2>/dev/null)" ]; then
    step "uv cache clean" uv_cleanup
  else
    log "skip: uv cache was cleaned within 28 days"
  fi
else
  log "skip: uv not found"
fi

log "finished"
