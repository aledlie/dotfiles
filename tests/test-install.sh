#!/usr/bin/env bash
# Run install.sh against throwaway $HOME and repo dirs to check how it handles
# DOTFILES_DIR overrides and malformed symlinks.conf rows. Never touches the real $HOME.
# Usage: ./tests/test-install.sh

set -euo pipefail

PASS=0
FAIL=0

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL="$(cd "$SCRIPT_DIR/.." && pwd)/install.sh"

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/test-install-XXXXXX")
trap 'rm -rf "$tmpdir"' EXIT

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; FAIL=$((FAIL + 1)); }

# Fresh fake repo ($tmpdir/<name>/repo) with files a and b, and an empty
# fake home ($tmpdir/<name>/home). $2 is the symlinks.conf content (printf %b).
setup() {
  local dir="$tmpdir/$1"
  mkdir -p "$dir/repo" "$dir/home"
  touch "$dir/repo/a" "$dir/repo/b"
  printf '%b' "$2" > "$dir/repo/symlinks.conf"
}

echo "=== install.sh tests ==="

# 1. A relative DOTFILES_DIR override must still produce absolute, working links.
setup rel 'a .a\n'
( cd "$tmpdir/rel" && HOME="$tmpdir/rel/home" DOTFILES_DIR=repo bash "$INSTALL" >/dev/null 2>&1 )
link="$(readlink "$tmpdir/rel/home/.a" 2>/dev/null || true)"
if [[ "$link" == /* && -e "$tmpdir/rel/home/.a" ]]; then
  pass "relative DOTFILES_DIR gives an absolute, resolving link"
else
  fail "relative DOTFILES_DIR gave link '$link'"
fi

# 2. A final row without a trailing newline is still installed.
setup nonl 'a .a\nb .b'
HOME="$tmpdir/nonl/home" DOTFILES_DIR="$tmpdir/nonl/repo" bash "$INSTALL" >/dev/null 2>&1
if [[ -L "$tmpdir/nonl/home/.b" ]]; then
  pass "last row without trailing newline is linked"
else
  fail "last row without trailing newline was skipped"
fi

# 3. A row with no target aborts before backing anything up.
setup notarget 'b\na .a\n'
if HOME="$tmpdir/notarget/home" DOTFILES_DIR="$tmpdir/notarget/repo" bash "$INSTALL" >/dev/null 2>&1; then
  fail "row with no target did not fail"
elif [[ -e "$tmpdir/notarget/home/.dotfiles.backup" ]]; then
  fail "row with no target failed, but only after starting a backup"
else
  pass "row with no target fails before any backup"
fi

# 4. A missing DOTFILES_DIR fails cleanly.
if HOME="$tmpdir/rel/home" DOTFILES_DIR="$tmpdir/does-not-exist" bash "$INSTALL" >/dev/null 2>&1; then
  fail "missing DOTFILES_DIR did not fail"
else
  pass "missing DOTFILES_DIR fails"
fi

# 5. Re-running is idempotent: no backup dir created for already-correct links.
setup rerun 'a .a\n'
HOME="$tmpdir/rerun/home" DOTFILES_DIR="$tmpdir/rerun/repo" bash "$INSTALL" >/dev/null 2>&1
HOME="$tmpdir/rerun/home" DOTFILES_DIR="$tmpdir/rerun/repo" bash "$INSTALL" >/dev/null 2>&1
if [[ ! -e "$tmpdir/rerun/home/.dotfiles.backup" ]]; then
  pass "re-run creates no backups"
else
  fail "re-run created a backup"
fi

echo ""
echo "=== Results: $PASS passed, $FAIL failed ==="
exit "$FAIL"
