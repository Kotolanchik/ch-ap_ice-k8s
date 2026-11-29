"""
ingest_transitpulse.py — Spark-джоба: ingest поездок TransitPulse в Iceberg.

Пишет в таблицу transitpulse.trips (REST catalog + MinIO warehouse).
Запуск в Compose:
  docker exec polylake-spark bash /opt/polylake/spark/bin/run-job.sh \\
    /opt/polylake/spark/jobs/ingest_transitpulse.py

Docs: docs/iceberg/spark-integration.md, docs/iceberg/time-travel.md
"""

from __future__ import annotations

import os
import sys
from datetime import datetime, timezone

# Allow `from spark_session import …` when submitted from jobs/
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from spark_session import build_spark  # noqa: E402


def ensure_schema(spark) -> None:
    spark.sql("CREATE NAMESPACE IF NOT EXISTS transitpulse")
    spark.sql(
        """
        CREATE TABLE IF NOT EXISTS transitpulse.trips (
          trip_id        STRING,
          driver_id      STRING,
          rider_id       STRING,
          city_id        INT,
          trip_start_ts  TIMESTAMP,
          trip_end_ts    TIMESTAMP,
          fare_cents     BIGINT,
          currency       STRING,
          status         STRING,
          surge_multiplier DOUBLE,
          updated_at     TIMESTAMP
        ) USING iceberg
        PARTITIONED BY (days(trip_start_ts), bucket(16, city_id))
        TBLPROPERTIES (
          'format-version' = '2',
          'write.format.default' = 'parquet',
          'write.parquet.compression-codec' = 'zstd',
          'write.delete.mode' = 'merge-on-read',
          'write.update.mode' = 'merge-on-read',
          'write.merge.mode' = 'merge-on-read'
        )
        """
    )


def ingest_demo_rows(spark) -> int:
    """Вставить демо-строки (если LANDING_URI не задан / нет parquet)."""
    now = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S")
    # DataFrame append — переживает schema evolution лучше, чем VALUES без всех колонок
    from pyspark.sql import Row
    from pyspark.sql import functions as F

    rows = [
        Row(
            trip_id="tp-job-001",
            driver_id="drv-1",
            rider_id="rid-1",
            city_id=1,
            trip_start_ts="2026-11-29 10:00:00",
            trip_end_ts="2026-11-29 10:25:00",
            fare_cents=1500,
            currency="USD",
            status="COMPLETED",
            surge_multiplier=1.0,
            updated_at=now,
        ),
        Row(
            trip_id="tp-job-002",
            driver_id="drv-2",
            rider_id="rid-2",
            city_id=1,
            trip_start_ts="2026-11-29 11:00:00",
            trip_end_ts="2026-11-29 11:40:00",
            fare_cents=2200,
            currency="USD",
            status="COMPLETED",
            surge_multiplier=1.2,
            updated_at=now,
        ),
        Row(
            trip_id="tp-job-003",
            driver_id="drv-1",
            rider_id="rid-3",
            city_id=2,
            trip_start_ts="2026-11-29 12:00:00",
            trip_end_ts="2026-11-29 12:15:00",
            fare_cents=980,
            currency="USD",
            status="COMPLETED",
            surge_multiplier=1.0,
            updated_at=now,
        ),
    ]
    df = spark.createDataFrame(rows)
    df = (
        df.withColumn("trip_start_ts", F.to_timestamp("trip_start_ts"))
        .withColumn("trip_end_ts", F.to_timestamp("trip_end_ts"))
        .withColumn("updated_at", F.to_timestamp("updated_at"))
        .withColumn("payment_method", F.lit(None).cast("string"))
    )
    # align to table schema (extra/missing cols after evolution)
    table_cols = [f.name for f in spark.table("transitpulse.trips").schema.fields]
    for col in table_cols:
        if col not in df.columns:
            df = df.withColumn(col, F.lit(None))
    df = df.select(*table_cols)
    df.writeTo("transitpulse.trips").append()
    row = spark.sql("SELECT count(*) AS c FROM transitpulse.trips").collect()[0]
    return int(row["c"])


def ingest_from_landing(spark, landing_uri: str) -> int:
    """Batch: landing Parquet → Iceberg trips (append)."""
    df = spark.read.parquet(landing_uri)
    df.writeTo("transitpulse.trips").option("merge-schema", "true").append()
    row = spark.sql("SELECT count(*) AS c FROM transitpulse.trips").collect()[0]
    return int(row["c"])


def main() -> int:
    landing = os.environ.get("LANDING_URI", "").strip()
    print("PolyLake TransitPulse ingest")
    spark = build_spark("polylake-ingest-transitpulse")
    try:
        ensure_schema(spark)
        if landing:
            print(f"Ingest from landing: {landing}")
            count = ingest_from_landing(spark, landing)
        else:
            print("No LANDING_URI — writing demo rows")
            count = ingest_demo_rows(spark)
        print(f"OK: transitpulse.trips count={count}")
        return 0
    finally:
        spark.stop()


if __name__ == "__main__":
    raise SystemExit(main())
