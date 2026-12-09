# claude() wrapper, shared by bash and zsh. Sourced from common.sh in
# interactive/login shells only.
#
# Everything here is for Claude Code alone, so none of it is exported to the
# shell: the wrapper hands it to the one `claude` process and nothing else.
#   - OTEL_EXPORTER_OTLP_*: standard names that every OpenTelemetry SDK reads, so
#     a global export would point any instrumented program at our collector.
#     Defaults are set (unexported) in otel.sh; an inherited value wins.
#   - META_EVAL_*: read by the judge hooks at spawn, so restart the CLI after a
#     change. `unset` either one in this shell to stop collecting.
#   - GITHUB_PERSONAL_ACCESS_TOKEN: the upstream github MCP plugin reads it from
#     the environment of the `claude` that launches it. Doppler's GITHUB_TOKEN
#     first, then `gh auth token`; left unset if neither has one.

# AA3 Gate 3b collection: all meta-eval arms from one session population.
# Same-family arm = the primary judge's model; cross-family arms = grok-4.3
# (5.1s vs grok-4.6's 18.3s inside a Stop hook) and gpt-5.4-mini (key: Doppler
# OPEN_AI_KEY, project LLM_MULTI_ARM_JUDGE_KEY). Rate 1 meta-evaluates every
# judged score (~0.3 explanation_quality records/session vs 0.03 at the 0.1
# default).
: "${META_EVAL_JUDGE_MODELS=claude-haiku-4-5-20251001,grok-4.3,gpt-5.4-mini}"
: "${META_EVAL_SAMPLE_RATE=1}"

claude() {
  local _gh_token=
  if [ -z "${GITHUB_PERSONAL_ACCESS_TOKEN:-}" ]; then
    _doppler_ensure_cache   # in this shell: a fetch inside $(...) would die with it
    _gh_token="$(doppler_get GITHUB_TOKEN 2>/dev/null)" || _gh_token=
    [ -n "$_gh_token" ] || _gh_token="$(gh auth token 2>/dev/null)" || _gh_token=
  fi
  # Subshell: the exports die with it. `command`, not exec: zsh's exec runs functions.
  (
    [ -n "$_gh_token" ] && export GITHUB_PERSONAL_ACCESS_TOKEN="$_gh_token"
    for _v in OTEL_EXPORTER_OTLP_PROTOCOL OTEL_EXPORTER_OTLP_COMPRESSION \
              OTEL_EXPORTER_OTLP_TIMEOUT OTEL_EXPORTER_OTLP_ENDPOINT \
              META_EVAL_JUDGE_MODELS META_EVAL_SAMPLE_RATE; do
      # shellcheck disable=SC2163 # exports the variable named by $_v
      eval "[ -n \"\${$_v:-}\" ]" && export "$_v"
    done
    command claude "$@"
  )
}
