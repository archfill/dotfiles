# Time Machine の SkipPaths (パス除外) を、git 領域のビルド・依存ディレクトリに合わせて保つ。
# 外付けボリュームでは tmutil addexclusion の通常の除外 (xattr) が効かないため、-p のパス除外を使う。
# writeShellApplication の text として使う (shebang と set -euo pipefail は向こうが付ける)。
#
# root の launchd daemon が、フルディスクアクセスを与えた専用の bash (macOS の /bin/bash の写し)
# で動かす前提 (hosts/*/darwin.nix)。外付けを読むのも tmutil addexclusion -p も、root でも
# フルディスクアクセスが要るため。/bin/bash (3.2) でも動くように書く。
#
# 使い方: tm-path-exclusions [--dry-run] --sentinels <sentinels.tsv> <root>...
#   sentinels.tsv は asimov のもの (dir, sentinel, ecosystem, note をタブ区切り)。
#   名前が dir に一致し、親ディレクトリに sentinel の glob に合うファイルがあるものが候補。
#   node_modules は sentinel を問わず候補にする。
#   root の配下で、もう存在しない SkipPaths は外す。root の外の SkipPaths には触らない。

usage() {
  echo "usage: tm-path-exclusions [--dry-run] --sentinels <sentinels.tsv> <root>..." >&2
  exit 2
}

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*"
}

# 現在の SkipPaths を 1 行 1 パスで返す (無ければ空)。
read_skip_paths() {
  local plist count i
  plist="$(/usr/bin/defaults export /Library/Preferences/com.apple.TimeMachine - 2>/dev/null)" || return 0
  count="$(/usr/bin/plutil -extract SkipPaths raw -o - - <<<"$plist" 2>/dev/null)" || return 0
  for ((i = 0; i < count; i++)); do
    /usr/bin/plutil -extract "SkipPaths.$i" raw -o - - <<<"$plist"
  done
}

# /Volumes/<name> 配下なら、その名前がマウントされているときだけ true。
volume_mounted() {
  local path="$1" name mp line
  case "$path" in
    /Volumes/*)
      name="${path#/Volumes/}"
      name="${name%%/*}"
      mp="/Volumes/$name"
      while IFS= read -r line; do
        [[ "$line" == *" on $mp ("* ]] && return 0
      done < <(/sbin/mount)
      return 1
      ;;
    *) return 0 ;;
  esac
}

is_covered() {
  local path="$1" s
  for s in ${skip_paths[@]+"${skip_paths[@]}"}; do
    if [ "$path" = "$s" ] || [[ "$path" == "$s"/* ]]; then return 0; fi
  done
  return 1
}

dry_run=0
sentinels=""
roots=()
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) dry_run=1 ;;
    --sentinels)
      shift
      [ $# -gt 0 ] || usage
      sentinels="$1"
      ;;
    -*) usage ;;
    *) roots+=("${1%/}") ;;
  esac
  shift
done
[ -n "$sentinels" ] && [ ${#roots[@]} -gt 0 ] || usage
[ -r "$sentinels" ] || { echo "sentinels file not readable: $sentinels" >&2; exit 1; }
if [ "$dry_run" -eq 0 ] && [ "$(id -u)" -ne 0 ]; then
  echo "root で実行してください (確認だけなら --dry-run)" >&2
  exit 1
fi

name_args=()
while IFS=$'\t' read -r dir _; do
  case "$dir" in '' | '#'*) continue ;; esac
  if [ ${#name_args[@]} -gt 0 ]; then name_args+=(-o); fi
  name_args+=(-name "$dir")
done <"$sentinels"

skip_paths=()
while IFS= read -r p; do
  if [ -n "$p" ]; then skip_paths+=("$p"); fi
done < <(read_skip_paths)

added=0
removed=0
kept=0
tab=$(printf '\t')

for root in "${roots[@]}"; do
  if ! volume_mounted "$root"; then
    log "skip: $root のボリュームがマウントされていない"
    continue
  fi
  # 読めないとき (フルディスクアクセスが外れたときなど) は、消えたと取り違えて
  # 外さないよう、この root では何もしない。
  if ! /bin/ls "$root" >/dev/null 2>&1; then
    log "error: $root を読めない (専用の bash のフルディスクアクセスを確かめる)"
    continue
  fi

  while IFS= read -r -d '' path; do
    if is_covered "$path"; then
      kept=$((kept + 1))
      continue
    fi
    if [ "$dry_run" -eq 1 ]; then
      log "would add: $path"
    else
      /usr/bin/tmutil addexclusion -p "$path"
      log "added: $path"
    fi
    skip_paths+=("$path")
    added=$((added + 1))
  done < <(
    # node_modules は sentinel を問わず候補にする (pnpm の workspace の直下は
    # package.json が無い)。中の入れ子の node_modules は拾わない。
    # shellcheck disable=SC2016  # bash -c の中身は子シェルで展開する
    /usr/bin/find "$root" -name .git -prune \
      -o -type d -name node_modules -prune -print0 \
      -o -type d \( "${name_args[@]}" \) \
      -exec /bin/bash -c '
        sentinels="$1"; path="$2"; tab="$3"
        parent="$(dirname "$path")"; name="$(basename "$path")"
        while IFS="$tab" read -r dir sentinel _; do
          [ "$dir" = "$name" ] || continue
          if compgen -G "$parent/$sentinel" >/dev/null; then exit 0; fi
        done < <(grep -v "^#" "$sentinels")
        exit 1
      ' _ "$sentinels" {} "$tab" \; -prune -print0 2>/dev/null
  )

  # この root の配下にあって、もう存在しない SkipPaths を外す。
  for s in ${skip_paths[@]+"${skip_paths[@]}"}; do
    if [[ "$s" == "$root"/* ]] && [ ! -e "$s" ]; then
      if [ "$dry_run" -eq 1 ]; then
        log "would remove: $s"
      else
        /usr/bin/tmutil removeexclusion -p "$s"
        log "removed: $s"
      fi
      removed=$((removed + 1))
    fi
  done
done

mode=""
if [ "$dry_run" -eq 1 ]; then mode=" (dry-run)"; fi
log "summary${mode}: added $added, removed $removed, kept $kept"
