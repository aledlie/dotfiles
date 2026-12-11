#!/usr/bin/env bash
# Test alias definitions and static exports from aliases.sh
# Usage: ./tests/test-aliases.sh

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

run_alias_checks() {
  local sh="$1"
  local alias_check_cmd tmpfile
  if [ "$sh" = "zsh" ]; then
    alias_check_cmd="whence -w"
  else
    alias_check_cmd="alias"
  fi

  tmpfile=$(mktemp "${TMPDIR:-/tmp}/alias-test-XXXXXX.sh")

  # Probe line first (needs interpolation); the heredoc below stays single-quoted
  printf 'export DOTFILES_DIR=%q SHELL_DIR=%q\nDOTFILES_FULL_INIT=1\n' "$DOTFILES_DIR" "$DOTFILES_DIR/shell" > "$tmpfile"

  # Pass shell-specific command via env var so heredoc stays single-quoted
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

# --- Convenience aliases ---
_check "alias ll defined" "$ALIAS_CHECK ll"
_check "alias la defined" "$ALIAS_CHECK la"
_check "alias l defined"  "$ALIAS_CHECK l"
_check "alias .. defined" "$ALIAS_CHECK .."
_check "alias ... defined" "$ALIAS_CHECK ..."
_check "alias .... defined" "$ALIAS_CHECK ...."

# --- Dynamic Doppler project exports ---
# Live-account checks need a populated projects cache; the background refresh
# may not have completed yet on a fresh machine, so gate on the cache file.
if [ -s "$DOTFILES_CACHE_DIR/doppler-projects.txt" ]; then
_check "DOPPLER_PROJECT_INTEGRITY_STUDIO set" '[ "$DOPPLER_PROJECT_INTEGRITY_STUDIO" = "integrity-studio" ]'
_check "DOPPLER_PROJECT_ANALYTICSBOT set" '[ "$DOPPLER_PROJECT_ANALYTICSBOT" = "analyticsbot" ]'
fi
_check "DOPPLER_CONFIG_DEFAULT is dev" '[ "$DOPPLER_CONFIG_DEFAULT" = "dev" ]'
_check "DOPPLER_CONFIG_PRODUCTION is production" '[ "$DOPPLER_CONFIG_PRODUCTION" = "production" ]'

# --- OTEL static exports ---
_check "OTEL_EXPORTER_OTLP_PROTOCOL set" '[ "$OTEL_EXPORTER_OTLP_PROTOCOL" = "http/protobuf" ]'
_check "OTEL_EXPORTER_OTLP_COMPRESSION set" '[ "$OTEL_EXPORTER_OTLP_COMPRESSION" = "gzip" ]'
# Guard, not export: a global OTEL_SERVICE_NAME hands the file shipper's
# identity to every process and corrupts shipper-stall detection (2026-08-13).
_check "OTEL_SERVICE_NAME not exported" '[ -z "$OTEL_SERVICE_NAME" ]'
# Standard OTLP names reach every OpenTelemetry SDK: set for claude() only.
_check "OTEL_EXPORTER_OTLP_* not exported" '! env | grep -q "^OTEL_EXPORTER_OTLP_"'
_check "META_EVAL_* not exported" '! env | grep -q "^META_EVAL_"'
_check "claude wrapper defined" 'command -v claude | grep -qv /'

# --- Sentry static exports ---
_check "SENTRY_DISPLAY_NAME set" '[ "$SENTRY_DISPLAY_NAME" = "integrity" ]'
_check "SENTRY_ORG_SLUG set" '[ "$SENTRY_ORG_SLUG" = "integrity-jq" ]'

# --- macOS-specific aliases (only on macOS) ---
if [ "$PLATFORM" = "macos" ]; then
  _check "alias localip defined" "$ALIAS_CHECK localip"
  _check "alias ip defined" "$ALIAS_CHECK ip"
  _check "alias flush defined" "$ALIAS_CHECK flush"
  _check "alias update defined" "$ALIAS_CHECK update"
fi
SCRIPT

  local output total=0
  # Drop any inherited Claude-only vars, so the not-exported checks test this config.
  output=$(ALIAS_CHECK="$alias_check_cmd" run_timeout "$TIMEOUT" env \
    -u META_EVAL_JUDGE_MODELS -u META_EVAL_SAMPLE_RATE \
    -u OTEL_EXPORTER_OTLP_PROTOCOL -u OTEL_EXPORTER_OTLP_COMPRESSION \
    -u OTEL_EXPORTER_OTLP_TIMEOUT -u OTEL_EXPORTER_OTLP_ENDPOINT \
    "$sh" "$tmpfile" </dev/null 2>/dev/null) || true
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

echo "=== Alias and export tests ==="

for sh in zsh bash; do
  command -v "$sh" >/dev/null 2>&1 || { echo "  SKIP: $sh not found"; continue; }
  echo ""
  echo "--- $sh ---"
  run_alias_checks "$sh"
done

echo ""
echo "=== Results: $PASS passed, $FAIL failed ==="
exit "$FAIL"
