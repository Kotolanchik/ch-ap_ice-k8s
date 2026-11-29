#!/usr/bin/env bash
# Run PolyLake Python generators.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

DOMAIN="all"
COUNT=50
OUT="data/out"
SEED=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --domain|-d) DOMAIN="$2"; shift 2 ;;
    --count|-c)  COUNT="$2"; shift 2 ;;
    --out|-o)    OUT="$2"; shift 2 ;;
    --seed|-s)   SEED="$2"; shift 2 ;;
    *) echo "Unknown arg: $1"; exit 1 ;;
  esac
done

PY="python3"
command -v python3 >/dev/null 2>&1 || PY="python"

ARGS=(data/generators/run_all.py --domain "$DOMAIN" --count "$COUNT" --out "$OUT")
if [[ -n "$SEED" ]]; then
  ARGS+=(--seed "$SEED")
fi

echo "==> $PY ${ARGS[*]}"
"$PY" "${ARGS[@]}"
echo "==> Done"
