#!/usr/bin/env bash
# Secrets reach only the command that asks for them (review 2026-12-08, item 1).
# Doppler is never contacted: the cache is stubbed and the load latch pre-set.
# Usage: ./tests/test-secrets-scope.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="${DOTFILES_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"

if ! command -v zsh >/dev/null 2>&1; then
  echo "  SKIP: zsh not found"
  exit 0
fi

PASS=0
FAIL=0

echo "=== Secret scoping tests ==="

probe=$(mktemp "${TMPDIR:-/tmp}/secrets-scope-XXXXXX.zsh")
trap 'rm -f "$probe"' EXIT
printf 'export DOTFILES_DIR=%q SHELL_DIR=%q\n' "$DOTFILES_DIR" "$DOTFILES_DIR/shell" > "$probe"
cat >> "$probe" <<'SCRIPT'
unset HF_TOKEN XAI_API_KEY EMPTY_KEY GITHUB_PERSONAL_ACCESS_TOKEN
source "$DOTFILES_DIR/shell/common.sh"
_DOPPLER_LOAD_ATTEMPTED=1
typeset -gA DOPPLER_CACHE
DOPPLER_CACHE=(HF_TOKEN hf-value GITHUB_TOKEN gh-value EMPTY_KEY "")

_check() {
  if eval "$2" >/dev/null 2>&1; then printf 'PASS:%s\n' "$1"; else printf 'FAIL:%s\n' "$1"; fi
}

_check "with_secrets exports the secret to the command" \
  '[[ "$(with_secrets HF_TOKEN -- printenv HF_TOKEN)" == hf-value ]]'
_check "with_secrets leaves the calling shell clean" \
  'with_secrets HF_TOKEN -- true; [[ -z "${HF_TOKEN+set}" ]]'
_check "with_secrets VAR=KEY maps to another Doppler key" \
  '[[ "$(with_secrets GITHUB_PERSONAL_ACCESS_TOKEN=GITHUB_TOKEN -- printenv GITHUB_PERSONAL_ACCESS_TOKEN)" == gh-value ]]'
_check "with_secrets leaves a missing secret unset, not empty" \
  '! with_secrets XAI_API_KEY -- printenv XAI_API_KEY'
_check "with_secrets leaves an empty secret unset, not empty" \
  '! with_secrets EMPTY_KEY -- printenv EMPTY_KEY'
_check "with_secrets keeps a value already set in the shell" \
  '[[ "$(HF_TOKEN=mine with_secrets HF_TOKEN -- printenv HF_TOKEN)" == mine ]]'
_check "with_secrets runs shell functions" \
  '_probe_fn() { print -r -- "$HF_TOKEN"; }; [[ "$(with_secrets HF_TOKEN -- _probe_fn)" == hf-value ]]'
_check "with_secrets returns the command status" \
  'with_secrets HF_TOKEN -- false; (( $? == 1 ))'
_check "with_secrets without -- is a usage error" \
  'with_secrets HF_TOKEN printenv; (( $? == 2 ))'
_check "with_secrets rejects an invalid name" \
  'with_secrets "BAD-NAME" -- true; (( $? == 2 ))'

# zshrc defines no secret exports: grep the source, since an interactive
# shell would pull in the user's whole environment.
_check "zshrc exports no secret variables" \
  '! grep -Eq "^[[:space:]]*export[[:space:]]+(GITHUB_PERSONAL_ACCESS_TOKEN|HF_TOKEN|AGENTMAIL_API_KEY|LLM_JUDGE_ANTHROPIC_KEY|XAI_API_KEY)=" "$SHELL_DIR/zsh/zshrc"'
SCRIPT

output=$(zsh "$probe" </dev/null 2>/dev/null) || true
total=0
while IFS= read -r line; do
  case "$line" in
    PASS:*) echo "  PASS: [zsh] ${line#PASS:}"; PASS=$((PASS + 1)); total=$((total + 1)) ;;
    FAIL:*) echo "  FAIL: [zsh] ${line#FAIL:}"; FAIL=$((FAIL + 1)); total=$((total + 1)) ;;
  esac
done <<< "$output"
if [ "$total" -eq 0 ]; then
  echo "  FAIL: [zsh] probe crashed (no output)"
  FAIL=$((FAIL + 1))
fi

echo ""
echo "=== Results: $PASS passed, $FAIL failed ==="
exit "$FAIL"
