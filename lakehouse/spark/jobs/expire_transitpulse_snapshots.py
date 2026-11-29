"""
expire_transitpulse_snapshots.py — expire_snapshots для TransitPulse trips.

Запуск:
  docker exec polylake-spark bash /opt/polylake/spark/bin/run-job.sh \\
    /opt/polylake/spark/jobs/expire_transitpulse_snapshots.py
"""

from __future__ import annotations

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from spark_session import build_spark  # noqa: E402


def expire_trips(spark) -> None:
    table = os.environ.get("TRANSITPULSE_TABLE", "transitpulse.trips")
    retain_last = int(os.environ.get("EXPIRE_RETAIN_LAST", "100"))
    older_than = os.environ.get("EXPIRE_OLDER_THAN", "2025-01-01 00:00:00")

    # Таблица должна существовать (создаёт ingest_transitpulse или SQL 01)
    # SHOW TABLES: колонки namespace/tableName зависят от версии — берём по индексу
    rows = spark.sql("SHOW TABLES IN transitpulse").collect()
    tables = []
    for r in rows:
        d = r.asDict(recursive=True)
        tables.append(d.get("tableName") or d.get("name") or list(d.values())[-1])
    if "trips" not in tables:
        raise RuntimeError(
            "transitpulse.trips отсутствует — сначала ingest_transitpulse.py или SQL 01"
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
    snaps = spark.sql(
        f"SELECT count(*) AS c FROM {table}.snapshots"
    ).collect()[0]["c"]
    print(
        f"OK: expire_snapshots for {table}; "
        f"retain_last={retain_last}; snapshots_now={snaps}"
    )


def main() -> int:
    print("PolyLake TransitPulse expire_snapshots")
    spark = build_spark("polylake-expire-transitpulse")
    try:
        expire_trips(spark)
        return 0
    finally:
        spark.stop()


if __name__ == "__main__":
    raise SystemExit(main())
