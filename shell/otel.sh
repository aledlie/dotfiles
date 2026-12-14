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
