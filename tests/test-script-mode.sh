#!/usr/bin/env bash
# Test common.sh's load mode: scripts get the environment only (no aliases or
# shell functions); interactive and login shells get the full setup.
# zsh is started through the repo's real zshenv/zprofile via a temp ZDOTDIR,
# so this exercises the actual entry point without touching ~/.zshenv.
# Usage: ./tests/test-script-mode.sh

set -euo pipefail

PASS=0
FAIL=0
TIMEOUT=30

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="${DOTFILES_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"

run_timeout() {
  if command -v timeout >/dev/null 2>&1; then timeout "$@"
  elif command -v gtimeout >/dev/null 2>&1; then gtimeout "$@"
  else shift; "$@"
  fi
}

# Shared check helper, prepended to every probe script.
CHECK_FN='_check() { if eval "$2" >/dev/null 2>&1; then printf "PASS:%s\n" "$1"; else printf "FAIL:%s\n" "$1"; fi; }'

# Run a probe and tally its PASS:/FAIL: lines. $1 is a label; the rest is the
# command to run, with the probe script on stdin.
tally() {
  local label="$1" output total=0 line
  shift
  output=$(run_timeout "$TIMEOUT" "$@" 2>/dev/null) || true
  while IFS= read -r line; do
    case "$line" in
      PASS:*) echo "  PASS: [$label] ${line#PASS:}"; PASS=$((PASS + 1)); total=$((total + 1)) ;;
      FAIL:*) echo "  FAIL: [$label] ${line#FAIL:}"; FAIL=$((FAIL + 1)); total=$((total + 1)) ;;
    esac
  done <<< "$output"
  if [ "$total" -eq 0 ]; then
    echo "  FAIL: [$label] invocation timed out or crashed (no output)"
    FAIL=$((FAIL + 1))
  fi
}

echo "=== Script vs interactive load mode ==="

if command -v zsh >/dev/null 2>&1; then
  zdot=$(mktemp -d)
  ln -s "$DOTFILES_DIR/shell/zsh/zshenv" "$zdot/.zshenv"
  ln -s "$DOTFILES_DIR/shell/zsh/zprofile" "$zdot/.zprofile"

  lean_zsh="$CHECK_FN"'
_check "DOTFILES_DIR resolves to this repo" "[ \"\$DOTFILES_DIR\" = \"'"$DOTFILES_DIR"'\" ]"
_check "no ll alias in scripts"       "[[ \$(whence -w ll) != *alias* ]]"
_check "no ls alias in scripts"       "[[ \$(whence -w ls) != *alias* ]]"
_check "no mkcd function in scripts"  "! typeset -f mkcd"
_check "secret helper still defined"  "typeset -f secret"
_check "PATH helper still defined"    "typeset -f _dotfiles_hoist_path"
_check "OTEL exports still set"       "[ \"\$OTEL_EXPORTER_OTLP_PROTOCOL\" = http/protobuf ]"
_check "OTEL_DEBUG not exported"      "[ -z \"\${OTEL_DEBUG+set}\" ]"
_check "load-mode flag not leaked"    "[ -z \"\${_dotfiles_full+set}\" ]"
_check "no Doppler project refresh"   "[ -z \"\${_DOPPLER_CACHE_CHECKED+set}\" ]"
_check "no claude wrapper in scripts" "[[ \$(whence -w claude) != *function* ]]"
'
  [[ "$OSTYPE" == darwin* ]] && lean_zsh+='_check "PATH has Homebrew in scripts" "[[ :\$PATH: == *:/opt/homebrew/bin:* ]]"
'
  full_zsh="$CHECK_FN"'
_check "ll alias in login shells"      "[[ \$(whence -w ll) == *alias* ]]"
_check "mkcd function in login shells" "typeset -f mkcd"
'
  echo ""
  echo "--- zsh -c (script) ---"
  tally "zsh script" env -u DOTFILES_DIR -u SHELL_DIR -u DOTFILES_FULL_INIT \
    ZDOTDIR="$zdot" zsh -c "$lean_zsh"
  echo ""
  echo "--- zsh -l -c (login) ---"
  tally "zsh login" env -u DOTFILES_DIR -u SHELL_DIR -u DOTFILES_FULL_INIT \
    ZDOTDIR="$zdot" zsh -l -c "$full_zsh"
  # Re-sourcing zshrc must not lose the helpers it calls.
  ln -s "$DOTFILES_DIR/shell/zsh/zshrc" "$zdot/.zshrc"
  resource_zsh="$CHECK_FN"'
_err=$(source "$ZDOTDIR/.zshrc" 2>&1 >/dev/null)
_check "re-sourcing zshrc: no command-not-found" "[[ \$_err != *\"command not found\"* ]]"
_check "_dotfiles_cache still defined" "typeset -f _dotfiles_cache"
'
  echo ""
  echo "--- zsh -i, zshrc sourced twice ---"
  tally "zsh re-source" env -u DOTFILES_DIR -u SHELL_DIR -u DOTFILES_FULL_INIT \
    ZDOTDIR="$zdot" zsh -i -c "$resource_zsh" </dev/null
  rm -rf "$zdot"
else
  echo "  SKIP: zsh not found"
fi

# bash scripts never read bashrc, so source common.sh the way its comment says
# a script should: set DOTFILES_DIR and SHELL_DIR first.
lean_bash="$CHECK_FN"'
source "$DOTFILES_DIR/shell/common.sh"
_check "no ll alias in scripts"          "! alias ll"
_check "no mkcd function in scripts"     "! declare -f mkcd"
_check "doppler_get still defined"       "declare -f doppler_get"
_check "OTEL_DEBUG not exported"         "[ -z \"\${OTEL_DEBUG+set}\" ]"
'
echo ""
echo "--- bash script sourcing common.sh ---"
tally "bash script" env -u DOTFILES_FULL_INIT DOTFILES_DIR="$DOTFILES_DIR" \
  SHELL_DIR="$DOTFILES_DIR/shell" bash -c "$lean_bash"

echo ""
echo "=== Results: $PASS passed, $FAIL failed ==="
exit "$FAIL"
