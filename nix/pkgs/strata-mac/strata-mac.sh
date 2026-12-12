# strata-mac: Mac の strata-metal（ローカル LLM サーバー）を手軽に操作する。
# 中身は localllm リポジトリの ops/strata-metal/run.sh を呼ぶだけ（起動・停止の実体はそちら）。
# リポジトリの場所は LOCALLLM_REPO（既定 ~/git/localllm）。
#   strata-mac start | stop | status | build   run.sh へそのまま渡す
#   strata-mac open                            止まっていれば起動してから Web UI を開く
#   strata-mac logs                            サーバーのログを追う
repo=${LOCALLLM_REPO:-$HOME/git/localllm}
run=$repo/ops/strata-metal/run.sh
url=http://127.0.0.1:10101/
log=/Volumes/Storage/archfill/Models/strata-metal/logs/server.log

if [ ! -x "$run" ]; then
  echo "strata-mac: $run が無い（LOCALLLM_REPO を確認）" >&2
  exit 1
fi

case "${1:-}" in
  start | stop | status | build)
    exec "$run" "$@" ;;
  open)
    curl -fsS --max-time 2 "${url}health" >/dev/null 2>&1 || "$run" start
    open "$url" ;;
  logs)
    exec tail -f "$log" ;;
  *)
    echo "使い方: strata-mac start|stop|status|build|open|logs" >&2
    exit 1 ;;
esac
