#!/usr/bin/env bash
# Test that common.sh sets up environment correctly
# Usage: ./tests/test-common-env.sh

set -euo pipefail

PASS=0
FAIL=0
TIMEOUT=30

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="${DOTFILES_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"

# GNU timeout isn't on stock macOS (Homebrew coreutils provides it); fall back
# to gtimeout, then to running without a timeout.
run_timeout() {
  if command -v timeout >/dev/null 2>&1; then timeout "$@"
  elif command -v gtimeout >/dev/null 2>&1; then gtimeout "$@"
  else shift; "$@"
  fi
}

run_env_checks() {
  local sh="$1"
  local tmpfile

  tmpfile=$(mktemp "${TMPDIR:-/tmp}/env-test-XXXXXX.sh")

  # Probe line first (needs interpolation); the heredoc below stays single-quoted
  printf 'export DOTFILES_DIR=%q SHELL_DIR=%q\nDOTFILES_FULL_INIT=1\n_SH=%q\n' "$DOTFILES_DIR" "$DOTFILES_DIR/shell" "$sh" > "$tmpfile"

  cat >> "$tmpfile" <<'SCRIPT'
source "$DOTFILES_DIR/shell/common.sh"

_check() {
  local desc="$1" cmd="$2"
  if eval "$cmd" >/dev/null 2>&1; then
    printf 'PASS:%s\n' "$desc"
  else
    printf 'FAIL:%s\n' "$desc"
  fi
}

# Platform detection
_check "PLATFORM is set" '[ -n "$PLATFORM" ]'
_check "PLATFORM is macos or linux" '[ "$PLATFORM" = "macos" ] || [ "$PLATFORM" = "linux" ]'

# Common exports
_check "EDITOR is set" '[ -n "$EDITOR" ]'
_check "HISTSIZE is set" '[ -n "$HISTSIZE" ]'
_check "HISTFILESIZE is set" '[ -n "$HISTFILESIZE" ]'
# History: local.sh values win; otherwise our defaults, not zsh's presets
# (HISTSIZE=30 SAVEHIST=0). Fresh shells, so the real local.sh can't interfere.
_hist_probe() { DOTFILES_LOCAL="$1" "$_SH" -c '. "$DOTFILES_DIR/shell/common.sh"; echo "$HISTSIZE $HISTFILESIZE $SAVEHIST"' 2>/dev/null; }
_loc=$(mktemp)
_hist_default=$(_hist_probe "$_loc")
printf 'HISTSIZE=123\nHISTFILESIZE=456\nSAVEHIST=789\n' > "$_loc"
_hist=$(_hist_probe "$_loc")
rm -f "$_loc"
_check "history defaults without local.sh values" '[ "$_hist_default" = "50000 100000 50000" ]'
_check "local.sh history values win" '[ "$_hist" = "123 456 789" ]'

# PATH entries
# _path_prepend skips directories that don't exist, so only assert the entries
# this machine actually has — a missing toolchain is not a PATH bug.
for _d in "$HOME/.local/bin" "$HOME/.pub-cache/bin"; do
  [ -d "$_d" ] || continue
  _check "PATH contains $_d" 'case ":$PATH:" in *":$_d:"*) true ;; *) false ;; esac'
done

# Homebrew (macOS)
if [ "$PLATFORM" = "macos" ]; then
  _check "PATH contains homebrew" 'echo "$PATH" | grep -qF "/opt/homebrew"'
fi

# mise shims on PATH in every shell (when mise is installed)
_mise_shims="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/shims"
if [ -d "$_mise_shims" ]; then
  _check "PATH contains mise shims" 'case ":$PATH:" in *":$_mise_shims:"*) true ;; *) false ;; esac'
  _check "mise shims precede homebrew" '[ "${PATH%%"$_mise_shims"*}" != "$PATH" ] && case "${PATH%%"$_mise_shims"*}" in *homebrew*) false ;; *) true ;; esac'
fi

# pipx default python (review 2026-12-08, item 3): set only to a real interpreter
_check "PIPX_DEFAULT_PYTHON unset or executable" '[ -z "${PIPX_DEFAULT_PYTHON:-}" ] || [ -x "$PIPX_DEFAULT_PYTHON" ]'

# _path_prepend removes every copy, adjacent ones included (review item 24)
_pp=$(mktemp -d)
_pp_try() { local saved="$PATH" r; PATH="$1"; _path_prepend "$_pp"; r="$PATH"; PATH="$saved"; printf '%s' "$r"; }
_check "_path_prepend drops adjacent duplicates" '[ "$(_pp_try "/x:$_pp:$_pp:/y")" = "$_pp:/x:/y" ]'
_check "_path_prepend drops duplicates at both ends" '[ "$(_pp_try "$_pp:/x:$_pp")" = "$_pp:/x" ]'
rmdir "$_pp"

# Sourcing chain: functions.sh and aliases.sh loaded
_check "functions.sh loaded (load_doppler_cache defined)" 'type load_doppler_cache'
_check "aliases.sh loaded (ll alias exists)" 'alias ll'
SCRIPT

  local output total=0
  output=$(run_timeout "$TIMEOUT" "$sh" "$tmpfile" </dev/null 2>/dev/null) || true
  rm -f "$tmpfile"

  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    case "$line" in
      PASS:*)
        echo "  PASS: [$sh] ${line#PASS:}"
        PASS=$((PASS + 1))
        total=$((total + 1))
        ;;
      FAIL:*)
        echo "  FAIL: [$sh] ${line#FAIL:}"
        FAIL=$((FAIL + 1))
        total=$((total + 1))
        ;;
    esac
  done <<< "$output"

  if [ "$total" -eq 0 ]; then
    echo "  FAIL: [$sh] invocation timed out or crashed (no output)"
    FAIL=$((FAIL + 1))
  fi
}

echo "=== Environment setup tests ==="

for sh in zsh bash; do
  command -v "$sh" >/dev/null 2>&1 || { echo "  SKIP: $sh not found"; continue; }
  echo ""
  echo "--- $sh ---"
  run_env_checks "$sh"
done

echo ""
echo "=== Results: $PASS passed, $FAIL failed ==="
exit "$FAIL"
