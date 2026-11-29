#!/usr/bin/env bash
# spark-submit Python job с Iceberg REST + MinIO.
# Usage:
#   /opt/polylake/spark/bin/run-job.sh /opt/polylake/spark/jobs/ingest_transitpulse.py

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "${SCRIPT_DIR}/spark-iceberg-env.sh"

JOB="${1:-}"
shift || true
if [[ -z "${JOB}" || ! -f "${JOB}" ]]; then
  echo "Usage: $0 <job.py> [args...]" >&2
  exit 2
fi

echo "[polylake] spark-submit ${JOB}"
# shellcheck disable=SC2046
exec "${SPARK_HOME}/bin/spark-submit" \
  $(spark_iceberg_args) \
  --master local[*] \
  "${JOB}" "$@"
