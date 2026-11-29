#!/usr/bin/env bash
# Запуск Spark SQL файла против Iceberg REST + MinIO.
# Usage (в контейнере polylake-spark):
#   /opt/polylake/spark/bin/run-spark-sql.sh /opt/polylake/sql/iceberg/01_create_transitpulse.sql
# С хоста:
#   docker exec polylake-spark bash /opt/polylake/spark/bin/run-spark-sql.sh /opt/polylake/sql/iceberg/01_create_transitpulse.sql

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "${SCRIPT_DIR}/spark-iceberg-env.sh"

SQL_FILE="${1:-}"
if [[ -z "${SQL_FILE}" || ! -f "${SQL_FILE}" ]]; then
  echo "Usage: $0 <path-to.sql>" >&2
  exit 2
fi

echo "[polylake] spark-sql -f ${SQL_FILE}"
# shellcheck disable=SC2046
exec "${SPARK_HOME}/bin/spark-sql" \
  $(spark_iceberg_args) \
  --master local[*] \
  -f "${SQL_FILE}"
