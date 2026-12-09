# OpenTelemetry exporter config, shared by bash and zsh. Sourced from common.sh.
# Exports plus one side effect: interactive shells run the hourly OBTOOL key sync
# (bottom of file). No secrets here (OTEL_API_KEY comes from doppler-secrets.sh).

export OTEL_CONFIG_DIR="$HOME/.claude"
export OTEL_DEBUG=1
export OTEL_EXPORTER_OTLP_PROTOCOL="http/protobuf"
export OTEL_EXPORTER_OTLP_COMPRESSION="gzip"
export OTEL_EXPORTER_OTLP_TIMEOUT="5000"
export OBTOOL_API_URL="https://api.integritystudio.ai"

# Default only: an inherited value wins. Hooks never see it (the CLI strips OTEL_*);
# the shipper reads ~/.claude/settings.json instead.
export OTEL_EXPORTER_OTLP_ENDPOINT="${OTEL_EXPORTER_OTLP_ENDPOINT:-https://ingest.integritystudio.ai}"

# Sync the OBTOOL API key, at most once an hour. Interactive shells only: this
# file is sourced from zshenv too, and scripts shouldn't pay for a sync. Uses
# `date +%s` (not zsh's $EPOCHSECONDS) so bash runs it as well.
case $- in
  *i*)
    _stamp="$OTEL_CONFIG_DIR/.sync-obtool-key.stamp"
    _sync="$OTEL_CONFIG_DIR/scripts/otel/sync-obtool-key.sh"
    if [ -x "$_sync" ]; then
      _mtime=$(stat -f%m "$_stamp" 2>/dev/null || stat -c%Y "$_stamp" 2>/dev/null) || _mtime=0
      if [ $(( $(date +%s) - _mtime )) -gt 3600 ]; then
        "$_sync" 2>/dev/null && touch "$_stamp"
      fi
    fi
    unset _stamp _sync _mtime
    ;;
esac
