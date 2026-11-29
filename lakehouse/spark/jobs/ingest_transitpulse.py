"""
ingest_transitpulse.py — stub (заглушка) Spark-джоба: ingest поездок TransitPulse в Iceberg.

Зачем: landing/stream → таблица transitpulse.trips (append или MERGE коррекций);
для daily backfill — overwritePartitions по days(trip_start_ts).

Поток (целевой): Redpanda topic → Spark micro-batch → polylake.transitpulse.trips.
См. docs/iceberg/spark-integration.md, docs/iceberg/time-travel.md
"""

from __future__ import annotations

import os
import sys


def build_spark():
    """SparkSession + Iceberg REST catalog (каркас)."""
    # Аналогично compact_sensorgrid.py — реальный builder с S3A/MinIO.
    raise NotImplementedError("Stub: подключите pyspark + Iceberg runtime")


def ingest_batch(spark, landing_uri: str) -> None:
    """Пример batch: landing Parquet → Iceberg trips.

    landing_uri пример:
      s3a://polylake-landing/transitpulse/trips/dt=2026-11-29/
    """
    # df = spark.read.parquet(landing_uri)
    # (
    #   df.writeTo("polylake.transitpulse.trips")
    #     .option("merge-schema", "true")
    #     .append()
    # )
    #
    # Идемпотентный дневной прогон:
    # df.writeTo("polylake.transitpulse.trips").overwritePartitions()
    print(f"[stub] would ingest from {landing_uri} into transitpulse.trips")


def merge_corrections(spark) -> None:
    """MERGE fare/status corrections (MoR) — споры по тарифу."""
    spark.sql(
        """
        -- MERGE INTO polylake.transitpulse.trips t
        -- USING polylake.transitpulse.trip_corrections_stage c
        -- ON t.trip_id = c.trip_id
        -- WHEN MATCHED THEN UPDATE SET
        --   fare_cents = c.fare_cents,
        --   status = c.status,
        --   updated_at = c.updated_at
        -- WHEN NOT MATCHED THEN INSERT *
        SELECT 1
        """
    )
    print("[stub] MERGE corrections planned (see row-level-updates.md)")


def main() -> int:
    landing = os.environ.get(
        "LANDING_URI",
        "s3a://polylake-landing/transitpulse/trips/dt=2026-11-29/",
    )
    print("PolyLake TransitPulse ingest stub")
    print("Docs: docs/iceberg/spark-integration.md")
    try:
        spark = build_spark()
        ingest_batch(spark, landing)
        if os.environ.get("APPLY_CORRECTIONS", "false").lower() == "true":
            merge_corrections(spark)
    except NotImplementedError as exc:
        print(f"OK (stub exit): {exc}", file=sys.stderr)
        return 0
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
