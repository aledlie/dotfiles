# OpenTelemetry exporter config, shared by bash and zsh. Sourced from common.sh.
# Static exports only: no secrets (OTEL_API_KEY comes from doppler-secrets.sh).

export OTEL_DEBUG=1
export OTEL_EXPORTER_OTLP_PROTOCOL="http/protobuf"
export OTEL_EXPORTER_OTLP_COMPRESSION="gzip"
export OTEL_EXPORTER_OTLP_TIMEOUT="5000"
export OBTOOL_API_URL="https://api.integritystudio.ai"
export OTEL_EXPORTER_OTLP_ENDPOINT="https://ingest.integritystudio.ai"
