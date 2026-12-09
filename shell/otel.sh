# OpenTelemetry exporter config, shared by bash and zsh. Sourced from common.sh.
# Static exports only: no secrets (OTEL_API_KEY comes from doppler-secrets.sh).

export OTEL_CONFIG_DIR="$HOME/.claude"   # zshrc reads it for the OBTOOL key sync
export OTEL_DEBUG=1
export OTEL_EXPORTER_OTLP_PROTOCOL="http/protobuf"
export OTEL_EXPORTER_OTLP_COMPRESSION="gzip"
export OTEL_EXPORTER_OTLP_TIMEOUT="5000"
export OBTOOL_API_URL="https://api.integritystudio.ai"

# Default only: an inherited value wins. Hooks never see it (the CLI strips OTEL_*);
# the shipper reads ~/.claude/settings.json instead.
export OTEL_EXPORTER_OTLP_ENDPOINT="${OTEL_EXPORTER_OTLP_ENDPOINT:-https://ingest.integritystudio.ai}"
