"""
PolyLake — stub Spark job: compaction / maintenance для SensorGrid telemetry.

Назначение (interview / local):
  1) rewrite_data_files  — уплотнить tiny Parquet от IoT ingest
  2) expire_snapshots    — укоротить историю (raw telemetry)
  3) remove_orphan_files — почистить хвосты aborted commits (осторожно с older_than)

Запуск (идея):
  spark-submit --master local[*] compact_sensorgrid.py
  или Kubernetes CronJob (см. docs/kubernetes/jobs-cronjobs.md)

Требует: Iceberg runtime jars, REST catalog, MinIO credentials в env.
"""

from __future__ import annotations

import os
import sys


def build_spark():
    """Создать SparkSession с каталогом polylake (REST + S3/MinIO).

    Реальная реализация потребует pyspark + iceberg-spark-runtime.
    Здесь — каркас с комментариями для собеседования.
    """
    # from pyspark.sql import SparkSession
    # return (
    #     SparkSession.builder
    #     .appName("polylake-compact-sensorgrid")
    #     .config("spark.sql.extensions", "org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions")
    #     .config("spark.sql.catalog.polylake", "org.apache.iceberg.spark.SparkCatalog")
    #     .config("spark.sql.catalog.polylake.type", "rest")
    #     .config("spark.sql.catalog.polylake.uri", os.environ["CATALOG_URI"])
    #     .config("spark.sql.catalog.polylake.warehouse", os.environ["WAREHOUSE"])
    #     .config("spark.sql.defaultCatalog", "polylake")
    #     # S3A → MinIO
    #     .config("spark.hadoop.fs.s3a.endpoint", os.environ["S3_ENDPOINT"])
    #     .config("spark.hadoop.fs.s3a.path.style.access", "true")
    #     .config("spark.hadoop.fs.s3a.access.key", os.environ["AWS_ACCESS_KEY_ID"])
    #     .config("spark.hadoop.fs.s3a.secret.key", os.environ["AWS_SECRET_ACCESS_KEY"])
    #     .getOrCreate()
    # )
    raise NotImplementedError("Stub: подключите pyspark + Iceberg runtime для реального запуска")


def compact_telemetry(spark) -> None:
    """Binpack rewrite для sensorgrid.telemetry + expire + orphans."""
    table = os.environ.get("SENSORGRID_TABLE", "sensorgrid.telemetry")
    retain_last = int(os.environ.get("EXPIRE_RETAIN_LAST", "20"))

    # 1) Compaction — ключ для IoT tiny files
    spark.sql(
        f"""
        CALL system.rewrite_data_files(
          table => '{table}',
          strategy => 'binpack',
          options => map(
            'target-file-size-bytes', '134217728',
            'min-input-files', '5'
          )
        )
        """
    )

    # 2) Expire — raw telemetry обычно короткий retention (в отличие от TransitPulse trips)
    spark.sql(
        f"""
        CALL system.expire_snapshots(
          table => '{table}',
          retain_last => {retain_last}
        )
        """
    )

    # 3) Orphans — только с безопасным older_than (в проде: now() - INTERVAL 2 DAYS)
    # spark.sql(f"CALL system.remove_orphan_files(table => '{table}')")
    print(f"[stub] compact pipeline planned for {table}; retain_last={retain_last}")


def main() -> int:
    print("PolyLake SensorGrid compaction stub")
    print("Docs: docs/iceberg/compaction-and-maintenance.md")
    print("K8s:  docs/kubernetes/jobs-cronjobs.md")
    try:
        spark = build_spark()
        compact_telemetry(spark)
    except NotImplementedError as exc:
        print(f"OK (stub exit): {exc}", file=sys.stderr)
        return 0
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
