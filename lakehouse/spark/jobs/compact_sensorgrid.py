"""
compact_sensorgrid.py — maintenance SensorGrid: rewrite_data_files + expire_snapshots.

Запуск:
  docker exec polylake-spark bash /opt/polylake/spark/bin/run-job.sh \\
    /opt/polylake/spark/jobs/compact_sensorgrid.py
"""

from __future__ import annotations

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from spark_session import build_spark  # noqa: E402


def ensure_telemetry(spark) -> None:
    spark.sql("CREATE NAMESPACE IF NOT EXISTS sensorgrid")
    spark.sql(
        """
        CREATE TABLE IF NOT EXISTS sensorgrid.telemetry (
          device_id  STRING,
          region     STRING,
          event_ts   TIMESTAMP,
          metric     STRING,
          value      DOUBLE,
          quality    INT,
          firmware_version STRING
        ) USING iceberg
        PARTITIONED BY (days(event_ts), bucket(8, device_id))
        TBLPROPERTIES (
          'format-version' = '2',
          'write.format.default' = 'parquet',
          'write.parquet.compression-codec' = 'zstd'
        )
        """
    )
    # Минимум данных, чтобы CALL не падал на пустой таблице
    cnt = spark.sql("SELECT count(*) AS c FROM sensorgrid.telemetry").collect()[0]["c"]
    if int(cnt) == 0:
        spark.sql(
            """
            INSERT INTO sensorgrid.telemetry VALUES
              ('dev-1', 'eu', TIMESTAMP '2026-11-29 08:00:00', 'temperature', 21.5, 1, '1.0.0'),
              ('dev-2', 'eu', TIMESTAMP '2026-11-29 08:01:00', 'temperature', 22.0, 1, '1.0.0'),
              ('dev-1', 'eu', TIMESTAMP '2026-11-29 08:02:00', 'humidity', 55.0, 1, '1.0.0')
            """
        )


def compact_telemetry(spark) -> None:
    table = os.environ.get("SENSORGRID_TABLE", "sensorgrid.telemetry")
    retain_last = int(os.environ.get("EXPIRE_RETAIN_LAST", "20"))

    # rewrite может no-op при малом числе файлов — это ок для smoke
    spark.sql(
        f"""
        CALL system.rewrite_data_files(
          table => '{table}',
          strategy => 'binpack',
          options => map(
            'target-file-size-bytes', '134217728',
            'min-input-files', '1'
          )
        )
        """
    )
    spark.sql(
        f"""
        CALL system.expire_snapshots(
          table => '{table}',
          retain_last => {retain_last}
        )
        """
    )
    print(f"OK: compact pipeline for {table}; retain_last={retain_last}")


def main() -> int:
    print("PolyLake SensorGrid compaction")
    spark = build_spark("polylake-compact-sensorgrid")
    try:
        ensure_telemetry(spark)
        compact_telemetry(spark)
        return 0
    finally:
        spark.stop()


if __name__ == "__main__":
    raise SystemExit(main())
