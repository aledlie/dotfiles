# OpenTelemetry config for Claude Code, shared by bash and zsh. Sourced from
# common.sh. No secrets here (OTEL_API_KEY comes from doppler-secrets.sh).

export OTEL_CONFIG_DIR="$HOME/.claude"
export OBTOOL_API_URL="https://api.integritystudio.ai"

# Standard OTEL_EXPORTER_OTLP_* names are read by every OpenTelemetry SDK, so
# they are set here but NOT exported: claude() (shell/claude.sh) passes them to
# `claude` alone. An inherited value wins. Hooks never see them (the CLI strips
# OTEL_*); the shipper reads ~/.claude/settings.json instead.
: "${OTEL_EXPORTER_OTLP_PROTOCOL:=http/protobuf}"
: "${OTEL_EXPORTER_OTLP_COMPRESSION:=gzip}"
: "${OTEL_EXPORTER_OTLP_TIMEOUT:=5000}"
: "${OTEL_EXPORTER_OTLP_ENDPOINT:=https://ingest.integritystudio.ai}"

# Sync the OBTOOL API key at most once an hour, in the background. Called from
# common.sh in interactive shells only. The stamp holds the last successful
# sync's epoch, read with builtins (no stat fork).
_otel_sync_obtool_key() {
  _stamp="$OTEL_CONFIG_DIR/.sync-obtool-key.stamp"
  _sync="$OTEL_CONFIG_DIR/scripts/otel/sync-obtool-key.sh"
  if [ -x "$_sync" ]; then
    _last=0
    [ -r "$_stamp" ] && read -r _last < "$_stamp"
    if _dotfiles_expired "$_last" 3600; then
      # `& disown`, not zsh's `&|`: bash parses this file too (see doppler-secrets.sh).
      (
        "$_sync" >/dev/null 2>&1 &&
          printf '%s\n' "${EPOCHSECONDS:-$(date +%s)}" > "$_stamp"
      ) &
      disown 2>/dev/null || true
    fi
  fi
  unset _stamp _sync _last
}
