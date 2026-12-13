
function precmd() {
  if [[ -n "$TMUX" ]]; then
    tmux refresh-client -S
  fi
}

function select-history() {
  BUFFER=$(history -n -r 1 | fzf --no-sort +m --query "$LBUFFER" --prompt="History > ")
  CURSOR="$#BUFFER"
  return 0
}

function dotfiles() {
  cd ~/dotfiles
  return 0
}

# Pi は ~/.pi/agent/auth.json の `!agent-auth read <NAME>` で key を必要時に取り出す。
# key は Pi の memory にだけ置き、環境変数へは注入しない（harness-configs の pi/README.md）。
# PI_BG_FEATURES は pi-background-tasks の機能選択: シェルジョブ(process)と読み取り専用委譲(delegate)のみ有効化。
function pi() {
  PI_BG_FEATURES="${PI_BG_FEATURES:-process,delegate}" command pi "$@"
}

# fj() のトークン取得: 鍵置き場にあればそこから、無ければ 1Password から読んで鍵置き場へ写す。
# 書き込み時もトークンを argv に載せない (security -i / secret-tool は stdin で受ける)。
function _fj_token() {
  local host="$1" ref="$2" service="com.archfill.fj" token
  if [[ -z "$FJ_REFRESH" ]]; then
    if [[ "$OSTYPE" == darwin* ]]; then
      token="$(security find-generic-password -s "$service" -a "$host" -w 2>/dev/null)"
    elif (( $+commands[secret-tool] )); then
      token="$(secret-tool lookup service "$service" host "$host" 2>/dev/null)"
    fi
    [[ -n "$token" ]] && { print -r -- "$token"; return 0; }
  fi

  token="$(op read "$ref")" || { print -u2 "fj: 1Password から $ref を読めませんでした"; return 1; }
  if [[ "$OSTYPE" == darwin* ]]; then
    print -r -- "add-generic-password -U -s $service -a $host -l \"Forgejo fj ($host)\" -w $token" |
      security -i >/dev/null 2>&1 || print -u2 "fj: Keychain への保存に失敗しました"
  elif (( $+commands[secret-tool] )); then
    print -rn -- "$token" | secret-tool store --label="Forgejo fj ($host)" service "$service" host "$host" ||
      print -u2 "fj: Secret Service への保存に失敗しました"
  fi
  print -r -- "$token"
}

# fj (forgejo-cli) はトークンを keys.json に平文で持ち、環境変数で渡す手段がない。
# 実行中だけトークンを keys.json に入れ、終了時に消す。トークンの正本は 1Password で、
# 毎回の承認を避けるため OS の鍵置き場 (macOS Keychain / Linux Secret Service) に写して読む。
# トークンを作り直したら FJ_REFRESH=1 fj ... で 1Password から取り直す。
# use-ssh などトークン以外の設定は keys.json にそのまま残る。
# remote は ssh://…:2222 なので、その host:port を API の host へ alias する。
function fj() {
  local host="${FJ_HOST:-forgejo.archfill.com}"
  local ref="${FJ_OP_REF:-op://Personal/Forgejo fj/credential}"
  local dir
  if [[ "$OSTYPE" == darwin* ]]; then
    dir="$HOME/Library/Application Support/forgejo-cli.forgejo-cli"
  else
    dir="${XDG_DATA_HOME:-$HOME/.local/share}/forgejo-cli"
  fi
  local keys="$dir/keys.json"

  local token
  token="$(_fj_token "$host" "$ref")" || return 1

  (
    umask 077
    mkdir -p "$dir"
    [[ -s "$keys" ]] || print '{"hosts":{},"aliases":{},"default_ssh":[]}' >"$keys"
    FJ_TOKEN="$token" jq --arg h "$host" \
      '.hosts[$h] = {type: "Application", token: env.FJ_TOKEN}
       | .aliases[$h + ":2222"] = $h' "$keys" >"$keys.tmp" &&
      mv "$keys.tmp" "$keys"
  ) || return 1
  unset token

  {
    command fj "$@"
  } always {
    jq --arg h "$host" 'del(.hosts[$h])' "$keys" >"$keys.tmp" && mv "$keys.tmp" "$keys"
  }
}

# ghq のリポジトリを「表示名<TAB>パス」で出す。表示名は ~ 始まり (~/git/kotorae, ~/dotfiles)。
# ghq は主 root の symlink を解決して返すので、主 root 配下は設定上のパス (~/git) に戻す。
function _ghq_candidates() {
  ghq list --full-path | awk -v rs="$(ghq root)/" -v lr="$(_ghq_primary_root)/" \
    -v h="$HOME/" -v OFS="\t" '{
    p = $0
    if (index(p, rs) == 1) p = lr substr(p, length(rs) + 1)
    l = p
    if (index(l, h) == 1) l = "~/" substr(l, length(h) + 1)
    print l, p
  }'
}

# 主 root の設定値 (symlink を解決しない)。ghq は最後の ghq.root を主 root にする
function _ghq_primary_root() {
  git config --path --get-all ghq.root | tail -n 1
}

# ghq-based project selection
function g() {
  local src=$(_ghq_candidates | fzf \
    --delimiter="\t" \
    --with-nth=1 \
    --height=50% \
    --layout=reverse \
    --border \
    --prompt="Project > " | cut -f2
  )
  
  if [[ -n "$src" ]]; then
    local repo_path="$src"
    echo "🚀 Changing to: $repo_path"
    cd "$repo_path"
    return 0
  fi
  return 1
}

# Quick ghq operations
function ghq-get() {
  if [[ "$#" -eq 0 ]]; then
    echo "Usage: ghq-get <repository-url>"
    echo "Example: ghq-get github.com/user/repo"
    return 1
  fi
  ghq get "$1" && g
  return 0
}

function gq() {
  local repo_path
  repo_path=$(_ghq_candidates | fzf --delimiter="\t" --with-nth=1 | cut -f2)
  [[ -n "$repo_path" ]] && cd "$repo_path" && exec "$SHELL"
}

# 削除候補は主 root (ghq get の clone 先) 配下だけ。追加 root の ~/harness-configs は実体なので出さない
function ghq-remove() {
  _ghq_candidates | awk -F "\t" -v rs="$(_ghq_primary_root)/" 'index($2, rs) == 1' |
    fzf --multi --delimiter="\t" --with-nth=1 | cut -f2 | xargs -I {} rm -rf {}
}

function ghq-clone() {
  ghq-get "$@"
  return "$?"
}

vibe() { eval "$(command vibe "$@")" }
