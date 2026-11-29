"""
Stub: Iceberg compaction job for SensorGrid telemetry.
Run later with Spark 3.5+ and iceberg-spark-runtime.

Example (not wired in v1 compose):
  spark-submit --packages org.apache.iceberg:iceberg-spark-runtime-3.5_2.12:1.5.2 \\
    lakehouse/spark/jobs/compact_sensorgrid.py
"""
# from pyspark.sql import SparkSession
#
# spark = (
#     SparkSession.builder
#     .appName("polylake-compact-sensorgrid")
#     .config("spark.sql.extensions", "org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions")
#     .config("spark.sql.catalog.polylake", "org.apache.iceberg.spark.SparkCatalog")
#     .config("spark.sql.catalog.polylake.type", "rest")
#     .config("spark.sql.catalog.polylake.uri", "http://localhost:8181")
#     .getOrCreate()
# )
# spark.sql("CALL polylake.system.rewrite_data_files(table => 'sensorgrid.telemetry')")
# spark.sql("CALL polylake.system.expire_snapshots(table => 'sensorgrid.telemetry', older_than => TIMESTAMP '2026-01-01')")

def main() -> None:
    print("Stub only: wire Spark + REST catalog to compact sensorgrid.telemetry")


if __name__ == "__main__":
    main()
