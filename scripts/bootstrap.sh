#!/usr/bin/env bash
# PolyLake bootstrap: dirs, compose up, wait health, create buckets & topics.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "==> PolyLake bootstrap (root: $ROOT)"

mkdir -p data/out \
  data/seeds/transitpulse \
  data/seeds/marketpulse \
  data/seeds/sensorgrid \
  compose

if [[ ! -f compose/.env ]]; then
  cp compose/.env.example compose/.env
  echo "  created compose/.env from .env.example"
fi

echo "==> docker compose up -d"
docker compose -f compose/docker-compose.yml --env-file compose/.env up -d

wait_http() {
  local url="$1"
  local timeout="${2:-120}"
  local start
  start=$(date +%s)
  while true; do
    if curl -sf "$url" >/dev/null 2>&1; then
      return 0
    fi
    if (( $(date +%s) - start > timeout )); then
      return 1
    fi
    sleep 3
  done
}

echo "==> Waiting for MinIO..."
if wait_http "http://127.0.0.1:9000/minio/health/live" 120; then
  echo "  MinIO OK"
else
  echo "  WARN: MinIO health not confirmed (continuing)"
fi

echo "==> Waiting for ClickHouse..."
if wait_http "http://127.0.0.1:8123/ping" 180; then
  echo "  ClickHouse OK"
else
  echo "  WARN: ClickHouse ping not confirmed (continuing)"
fi

echo "==> Creating Redpanda topics"
topics=(
  transitpulse.trips
  transitpulse.vehicles
  marketpulse.orders
  marketpulse.prices
  sensorgrid.telemetry
  sensorgrid.alerts
)
for t in "${topics[@]}"; do
  if docker exec polylake-redpanda rpk topic create "$t" --brokers redpanda:9092 2>/dev/null; then
    echo "  topic $t"
  else
    echo "  topic $t (may already exist)"
  fi
done

echo "==> MinIO buckets (via minio-init service)"
docker compose -f compose/docker-compose.yml --env-file compose/.env up minio-init >/dev/null 2>&1 || true

echo "==> Bootstrap complete."
echo "    Next: ./scripts/smoke.sh"
