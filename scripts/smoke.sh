#!/usr/bin/env bash
# PolyLake smoke checks: MinIO, Redpanda, ClickHouse HTTP + SELECT 1.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
failed=0

ok()   { echo "  [OK] $*"; }
fail() { echo "  [FAIL] $*"; failed=$((failed + 1)); }

echo "==> PolyLake smoke"

if curl -sf "http://127.0.0.1:9000/minio/health/live" >/dev/null; then
  ok "MinIO health/live"
else
  fail "MinIO unreachable"
fi

if docker exec polylake-redpanda rpk cluster health >/dev/null 2>&1; then
  ok "Redpanda cluster health"
else
  fail "Redpanda rpk health"
fi

ping_body="$(curl -sf "http://127.0.0.1:8123/ping" || true)"
if [[ "${ping_body}" == "Ok." ]]; then
  ok "ClickHouse /ping"
else
  fail "ClickHouse ping (got: ${ping_body})"
fi

sel="$(curl -sf "http://127.0.0.1:8123/?query=SELECT%201" || true)"
if [[ "${sel}" == "1" ]]; then
  ok "ClickHouse SELECT 1"
else
  fail "ClickHouse SELECT 1 (got: ${sel})"
fi

if [[ "$failed" -eq 0 ]]; then
  echo "==> Smoke PASSED"
  exit 0
else
  echo "==> Smoke FAILED ($failed checks)"
  exit 1
fi
