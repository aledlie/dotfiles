#!/usr/bin/env bash
# Test utility functions from functions.sh
# Usage: ./tests/test-functions.sh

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

run_fn_checks() {
  local sh="$1"
  local fn_exists tmpfile
  if [ "$sh" = "zsh" ]; then
    fn_exists="whence"
  else
    fn_exists="declare -f"
  fi

  tmpfile=$(mktemp "${TMPDIR:-/tmp}/fn-test-XXXXXX.sh")

  # Probe line first (needs interpolation); the heredoc below stays single-quoted
  printf 'export DOTFILES_DIR=%q SHELL_DIR=%q\nDOTFILES_FULL_INIT=1\n' "$DOTFILES_DIR" "$DOTFILES_DIR/shell" > "$tmpfile"

  # Pass shell-specific command via env var so heredoc can stay single-quoted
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

# --- Function existence ---
for fn in load_doppler_cache doppler_get doppler_cache_info doppler_cache_has doppler_cache_debug dirsize mkcd extract findproc backup git_current_branch newbranch; do
  _check "function $fn defined" "$FN_EXISTS $fn"
done

# --- doppler_get behavior ---
result=$(doppler_get "NONEXISTENT_KEY_12345" "fallback_value")
_check "doppler_get returns default for missing key" '[ "$result" = "fallback_value" ]'

result=$(doppler_get "NONEXISTENT_KEY_12345")
_check "doppler_get returns empty for missing key without default" '[ -z "$result" ]'

result=$(doppler_get "" "empty_key_default")
_check "doppler_get returns default for empty key" '[ "$result" = "empty_key_default" ]'

# --- load_doppler_cache shell-compat guard ---
# On bash < 4 (e.g. macOS system bash 3.2) associative arrays are unavailable,
# so load_doppler_cache must bail with a helpful message instead of crashing.
if [ -n "${BASH_VERSION:-}" ] && [ "${BASH_VERSINFO[0]:-0}" -lt 4 ]; then
  err=$(load_doppler_cache "integrity-studio" "dev" 2>&1 >/dev/null)
  rc=$?
  _check "load_doppler_cache exits non-zero on bash <4" '[ "$rc" -ne 0 ]'
  _check "load_doppler_cache prints bash-version warning" 'echo "$err" | grep -q "bash"'
  _check "load_doppler_cache does not crash the shell" 'true'

  # Review 2026-12-08 item 4: with no cache, doppler_get asks doppler directly.
  # A stub on PATH stands in for the CLI so the test never touches the network.
  _stub_dir=$(mktemp -d)
  printf '%s\n' '#!/bin/sh' \
    'for a; do last=$a; done' \
    'case "$last" in STUB_KEY) printf "stub-value\n" ;; OBTOOL_API_KEY) printf "aliased\n" ;; *) exit 1 ;; esac' \
    > "$_stub_dir/doppler"
  chmod +x "$_stub_dir/doppler"
  _saved_path=$PATH
  PATH="$_stub_dir:$PATH"
  _check "doppler_get fetches directly on bash <4" '[ "$(doppler_get STUB_KEY)" = "stub-value" ]'
  _check "doppler_get resolves aliases on bash <4" '[ "$(doppler_get OTEL_API_KEY)" = "aliased" ]'
  _check "doppler_get default on fetch failure (bash <4)" '[ "$(doppler_get NOPE_KEY dflt)" = "dflt" ]'
  _check "doppler_get fails on missing key (bash <4)" '! doppler_get NOPE_KEY'
  _check "doppler_get rejects non-identifier keys (bash <4)" '[ "$(doppler_get "a[\$(id)]" dflt)" = "dflt" ]'
  _check "doppler_cache_has fetches directly on bash <4" '[ "$(doppler_cache_has STUB_KEY)" = "found: STUB_KEY" ]'
  _check "doppler_cache_has resolves aliases on bash <4" '[ "$(doppler_cache_has OTEL_API_KEY)" = "found: OTEL_API_KEY" ]'
  PATH=$_saved_path
  rm -rf "$_stub_dir"
fi

# --- doppler_cache_has resolves aliases (shells with a cache) ---
if ! _doppler_no_cache; then
  (
    _DOPPLER_LOAD_ATTEMPTED=1
    typeset -A DOPPLER_CACHE   # unset until a load; the earlier reads ran in $(...)
    DOPPLER_CACHE[OBTOOL_API_KEY]=x
    _check "doppler_cache_has resolves aliases" '[ "$(doppler_cache_has OTEL_API_KEY)" = "found: OTEL_API_KEY" ]'
    _check "doppler_cache_has reports missing keys" '[ "$(doppler_cache_has NOPE_KEY_12345)" = "missing: NOPE_KEY_12345" ]'
  )
fi

# --- doppler_export_all (zsh only) ---
if [ -n "${ZSH_VERSION:-}" ]; then
  (
    _DOPPLER_LOAD_ATTEMPTED=1
    typeset -A DOPPLER_CACHE
    DOPPLER_CACHE=(OBTOOL_API_KEY aliased PLAIN_KEY plain EMPTY_KEY "" DOPPLER_PROJECT meta)
    _rebuild_doppler_all_secrets
    unset OTEL_API_KEY OBTOOL_API_KEY PLAIN_KEY EMPTY_KEY DOPPLER_PROJECT
    doppler_export_all 2>/dev/null; _rc=$?
    _check "doppler_export_all returns 0 despite skips" '[ "$_rc" -eq 0 ]'
    _check "doppler_export_all exports under the env alias" '[ "$OTEL_API_KEY" = aliased ] && [ -z "${OBTOOL_API_KEY+set}" ]'
    _check "doppler_export_all exports plain keys" '[ "$(printenv PLAIN_KEY)" = plain ]'
    _check "doppler_export_all skips empty values and DOPPLER_* metadata" '[ -z "${EMPTY_KEY+set}" ] && [ -z "${DOPPLER_PROJECT+set}" ]'
  )
fi

# --- doppler_cache_info output ---
info=$(doppler_cache_info)
_check "doppler_cache_info shows project" 'echo "$info" | grep -q "Project:"'
_check "doppler_cache_info shows config" 'echo "$info" | grep -q "Config:"'
_check "doppler_cache_info shows secrets count" 'echo "$info" | grep -q "Secrets:"'

# --- mkcd behavior ---
_mkcd_parent=$(mktemp -d)
test_dir="$_mkcd_parent/mkcd_test"
(
  mkcd "$test_dir"
  _check "mkcd creates directory" '[ -d "$test_dir" ]'
  _check "mkcd changes to directory" '[ "$(pwd)" = "$test_dir" ]'
)
rm -rf "$_mkcd_parent"

# --- backup behavior ---
_backup_dir=$(mktemp -d)
test_file="$_backup_dir/testfile"
echo "test content" > "$test_file"
backup "$test_file"
backup_file=$(printf '%s\n' "$test_file".backup.* | head -1)
_check "backup creates timestamped copy" '[ -n "$backup_file" ] && [ -f "$backup_file" ]'
_check "backup preserves content" 'diff -q "$test_file" "$backup_file"'
rm -rf "$_backup_dir"

# --- git_current_branch ---
cd "$DOTFILES_DIR"
branch=$(git_current_branch)
_check "git_current_branch returns non-empty" '[ -n "$branch" ]'

# --- extract error handling ---
result=$(extract "/nonexistent/file.tar.gz" 2>&1) || true
_check "extract reports error for missing file" 'echo "$result" | grep -q "not a valid file"'
SCRIPT

  local output total=0
  output=$(FN_EXISTS="$fn_exists" run_timeout "$TIMEOUT" "$sh" "$tmpfile" </dev/null 2>/dev/null) || true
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

echo "=== Utility function tests ==="

for sh in zsh bash; do
  command -v "$sh" >/dev/null 2>&1 || { echo "  SKIP: $sh not found"; continue; }
  echo ""
  echo "--- $sh ---"
  run_fn_checks "$sh"
done

echo ""
echo "=== Results: $PASS passed, $FAIL failed ==="
exit "$FAIL"
