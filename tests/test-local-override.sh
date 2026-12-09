#!/usr/bin/env bash
# Test the per-machine override file (~/.config/dotfiles/local.sh) that
# common.sh sources before its defaults. DOTFILES_LOCAL points it at a temp file.
# Usage: ./tests/test-local-override.sh

set -euo pipefail

PASS=0
FAIL=0

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="${DOTFILES_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/local-override-XXXXXX")
trap 'rm -rf "$tmpdir"' EXIT

local_file="$tmpdir/local.sh"
printf 'export CODE_DIR=%q\n' "$tmpdir/code" > "$local_file"

# Print CODE_DIR and GOPATH after sourcing common.sh in script mode.
# $1 shell, $2 DOTFILES_LOCAL value, $3 inherited CODE_DIR (empty = unset).
probe() {
  local sh="$1" local_path="$2" inherited="$3"
  env -u CODE_DIR -u GOPATH ${inherited:+CODE_DIR="$inherited"} \
    DOTFILES_DIR="$DOTFILES_DIR" SHELL_DIR="$DOTFILES_DIR/shell" \
    DOTFILES_LOCAL="$local_path" \
    "$sh" -c 'source "$SHELL_DIR/common.sh"; printf "%s|%s\n" "$CODE_DIR" "$GOPATH"'
}

check() {
  local desc="$1" got="$2" want="$3"
  if [ "$got" = "$want" ]; then
    echo "  PASS: $desc"; PASS=$((PASS + 1))
  else
    echo "  FAIL: $desc (got '$got', want '$want')"; FAIL=$((FAIL + 1))
  fi
}

echo "=== Local override file ==="
for sh in bash zsh; do
  command -v "$sh" >/dev/null 2>&1 || { echo "  - $sh (skipped: not installed)"; continue; }
  check "$sh: local file sets CODE_DIR and GOPATH follows" \
    "$(probe "$sh" "$local_file" "")" "$tmpdir/code|$tmpdir/code/go"
  check "$sh: no local file keeps the default" \
    "$(probe "$sh" "$tmpdir/missing.sh" "")" "$HOME/Developer/code|$HOME/Developer/code/go"
  check "$sh: inherited CODE_DIR kept without a local file" \
    "$(probe "$sh" "$tmpdir/missing.sh" "/srv/code")" "/srv/code|/srv/code/go"
done

echo ""
echo "=== Results: $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
