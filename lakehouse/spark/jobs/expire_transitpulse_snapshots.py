"""
expire_transitpulse_snapshots.py — stub (заглушка) Spark-джоба: expire snapshots TransitPulse.

Зачем: урезать историю snapshot (снимок состояния таблицы) у trips с длинным retention
для аудита тарифов; SensorGrid обычно короче (см. compact_sensorgrid.py).

Запуск (когда есть PySpark + Iceberg runtime):
  set CATALOG_URI=http://localhost:8181/
  set WAREHOUSE=s3://polylake-warehouse/
  set S3_ENDPOINT=http://localhost:9000
  spark-submit --packages org.apache.iceberg:iceberg-spark-runtime-3.5_2.12:<версия> \\
    lakehouse/spark/jobs/expire_transitpulse_snapshots.py

Stub без кластера:
  python lakehouse/spark/jobs/expire_transitpulse_snapshots.py
"""

from __future__ import annotations

import os
import sys


def build_spark():
    raise NotImplementedError("Stub: подключите pyspark + iceberg-spark-runtime")


def expire_trips(spark) -> None:
    table = os.environ.get("TRANSITPULSE_TABLE", "transitpulse.trips")
    retain_last = int(os.environ.get("EXPIRE_RETAIN_LAST", "100"))
    older_than = os.environ.get(
        "EXPIRE_OLDER_THAN",
        "2025-01-01 00:00:00",
    )

    spark.sql(
        f"""
        CALL system.expire_snapshots(
          table => '{table}',
          older_than => TIMESTAMP '{older_than}',
          retain_last => {retain_last}
        )
        """
    )
    print(f"[stub] expire_snapshots planned for {table}; retain_last={retain_last}")


def main() -> int:
    print("PolyLake TransitPulse expire_snapshots stub")
    print("Docs: docs/iceberg/acid-transactions.md, compaction-and-maintenance.md")
    try:
        spark = build_spark()
        expire_trips(spark)
    except NotImplementedError as exc:
        print(f"OK (stub exit): {exc}", file=sys.stderr)
        return 0
    return 0


if __name__ == "__main__":
    raise SystemExit(main())