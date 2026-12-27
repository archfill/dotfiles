#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
AX_NIX="$DOTFILES_DIR/nix/pkgs/ax/default.nix"

# Nix system -> Ax GitHub release asset suffix.
platform_for_system() {
  case "$1" in
    aarch64-darwin) echo "darwin-arm64" ;;
    x86_64-darwin) echo "darwin-x64" ;;
    x86_64-linux) echo "linux-x64" ;;
    aarch64-linux) echo "linux-arm64" ;;
    *) return 1 ;;
  esac
}

usage() {
  cat <<'USAGE'
Usage:
  bin/ax-update.sh [VERSION]
  VERSION=0.1.26 bin/ax-update.sh

If VERSION is omitted, the latest GitHub release of yusukebe/ax is used.
Only the entry for the current machine's Nix system is updated; entries for
other systems are left untouched and can be refreshed on those hosts.
USAGE
}

latest_version() {
  curl -fsSL "https://api.github.com/repos/yusukebe/ax/releases/latest" |
    python3 -c '
import json
import sys

tag = json.load(sys.stdin)["tag_name"]
print(tag[1:] if tag.startswith("v") else tag)
'
}

prefetch_hash() {
  local version="$1"
  local platform="$2"
  local url="https://github.com/yusukebe/ax/releases/download/v${version}/ax-${platform}"

  nix store prefetch-file --hash-type sha256 --json "$url" |
    python3 -c 'import json,sys; print(json.load(sys.stdin)["hash"])'
}

update_ax_nix() {
  local system="$1"
  local version="$2"
  local hash="$3"

  python3 - "$AX_NIX" "$system" "$version" "$hash" <<'PY'
import re
import sys
from pathlib import Path

path = Path(sys.argv[1])
system, version, hash_value = sys.argv[2:5]
text = path.read_text()

# Rewrite only this system's entry inside the `sources` attrset.
pattern = rf'("{re.escape(system)}" = \{{\s*version = )"[^"]+"(;\s*hash = )"[^"]+"(;)'
text, count = re.subn(
    pattern, rf'\g<1>"{version}"\g<2>"{hash_value}"\g<3>', text, count=1
)
if count != 1:
    raise SystemExit(f"Missing sources entry for {system}")

path.write_text(text)
PY
}

main() {
  if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
  fi
  if [[ "$#" -gt 1 ]]; then
    usage >&2
    exit 2
  fi

  local version="${1:-${VERSION:-}}"
  version="${version#v}"
  if [[ -z "$version" ]]; then
    echo "==> Resolving latest Ax version from GitHub releases"
    version="$(latest_version)"
  fi

  if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+([.-][A-Za-z0-9._-]+)?$ ]]; then
    echo "Invalid Ax version: $version" >&2
    exit 1
  fi

  local system platform
  system="$(nix eval --impure --raw --expr builtins.currentSystem)"
  if ! platform="$(platform_for_system "$system")"; then
    echo "Unsupported Nix system: $system" >&2
    exit 1
  fi
  if ! grep -q "^    \"$system\" = {" "$AX_NIX"; then
    echo "No sources entry for $system in $AX_NIX" >&2
    exit 1
  fi

  local current_version
  current_version="$(
    sed -n "/^    \"$system\" = {/,/};/s/^      version = \"\(.*\)\";$/\1/p" "$AX_NIX" | head -1
  )"
  if [[ "$version" == "$current_version" ]]; then
    echo "==> $system is already at Ax version $version; nothing to do"
    exit 0
  fi

  echo "==> Ax version: $version"
  echo "==> Prefetching $system"
  local hash
  hash="$(prefetch_hash "$version" "$platform")"

  update_ax_nix "$system" "$version" "$hash"
  echo "==> Updated $system entry in nix/pkgs/ax/default.nix"
}

main "$@"
