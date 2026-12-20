# muse-mac: Mac の Splash（Muse Glimmer 1.5、ローカル LLM サーバー）を手軽に操作する。
# 中身は localllm リポジトリの ops/splash/run.sh を呼ぶだけ（起動・停止の実体はそちら）。
# リポジトリの場所は LOCALLLM_REPO（既定 ~/git/localllm）。
#   muse-mac start [追加引数...]      run.sh へそのまま渡す（例: start --max-context 256K）
#   muse-mac stop | status | logs     run.sh へそのまま渡す
#   muse-mac open                     止まっていれば起動してから Web UI を開く
#   muse-mac hermes [引数...]         止まっていれば起動してから Hermes を Muse につなぐ
repo=${LOCALLLM_REPO:-$HOME/git/localllm}
run=$repo/ops/splash/run.sh
url=http://127.0.0.1:8000/

if [ ! -x "$run" ]; then
  echo "muse-mac: $run が無い（LOCALLLM_REPO を確認）" >&2
  exit 1
fi

ensure_started() {
  curl -fsS --max-time 2 "${url}ready" >/dev/null 2>&1 || "$run" start
}

case "${1:-}" in
  start | stop | status | logs)
    exec "$run" "$@" ;;
  open)
    ensure_started
    open "$url" ;;
  hermes)
    ensure_started
    exec splash "$@" ;;
  *)
    echo "使い方: muse-mac start|stop|status|logs|open|hermes" >&2
    exit 1 ;;
esac
