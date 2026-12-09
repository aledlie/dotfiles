# OpenTelemetry exporter config, shared by bash and zsh. Sourced from common.sh.
# Exports plus one side effect: interactive shells run the hourly OBTOOL key sync
# (bottom of file). No secrets here (OTEL_API_KEY comes from doppler-secrets.sh).

export OTEL_CONFIG_DIR="$HOME/.claude"
export OTEL_EXPORTER_OTLP_PROTOCOL="http/protobuf"
export OTEL_EXPORTER_OTLP_COMPRESSION="gzip"
export OTEL_EXPORTER_OTLP_TIMEOUT="5000"
export OBTOOL_API_URL="https://api.integritystudio.ai"

# Default only: an inherited value wins. Hooks never see it (the CLI strips OTEL_*);
# the shipper reads ~/.claude/settings.json instead.
export OTEL_EXPORTER_OTLP_ENDPOINT="${OTEL_EXPORTER_OTLP_ENDPOINT:-https://ingest.integritystudio.ai}"

# Sync the OBTOOL API key at most once an hour, in interactive shells only. The
# stamp holds the last sync's epoch, read with builtins (no stat fork);
# $EPOCHSECONDS (zshenv loads it) avoids `date` where the shell has it.
case $- in
  *i*)
    _stamp="$OTEL_CONFIG_DIR/.sync-obtool-key.stamp"
    _sync="$OTEL_CONFIG_DIR/scripts/otel/sync-obtool-key.sh"
    if [ -x "$_sync" ]; then
      _last=0
      [ -r "$_stamp" ] && read -r _last < "$_stamp"
      case $_last in ''|*[!0-9]*) _last=0 ;; esac
      _now=${EPOCHSECONDS:-$(date +%s)}
      if [ $(( _now - _last )) -gt 3600 ]; then
        "$_sync" 2>/dev/null && printf '%s\n' "$_now" > "$_stamp"
      fi
    fi
    unset _stamp _sync _last _now
    ;;
esac
