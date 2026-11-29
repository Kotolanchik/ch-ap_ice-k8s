#!/usr/bin/env bash
# Общие флаги Spark + Iceberg для spark-sql / spark-submit / pyspark.
# Iceberg 1.6.x согласован с tabulario/iceberg-rest:1.6.0.

set -euo pipefail

export SPARK_HOME="${SPARK_HOME:-/opt/spark}"
export SPARK_CONF_DIR="${SPARK_CONF_DIR:-/opt/polylake/spark/conf}"

# Packages: runtime (SparkCatalog + extensions) + AWS bundle (S3FileIO / MinIO)
ICEBERG_VER="${ICEBERG_VER:-1.6.1}"
export POLYLAKE_SPARK_PACKAGES="${POLYLAKE_SPARK_PACKAGES:-org.apache.iceberg:iceberg-spark-runtime-3.5_2.12:${ICEBERG_VER},org.apache.iceberg:iceberg-aws-bundle:${ICEBERG_VER}}"

POLYLAKE_IVY_CACHE="${POLYLAKE_IVY_CACHE:-/opt/polylake/spark/.ivy2}"
mkdir -p "${POLYLAKE_IVY_CACHE}"

spark_iceberg_args() {
  echo --packages "${POLYLAKE_SPARK_PACKAGES}" \
    --conf "spark.jars.ivy=${POLYLAKE_IVY_CACHE}" \
    --conf "spark.sql.extensions=org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions" \
    --conf "spark.sql.catalog.polylake=org.apache.iceberg.spark.SparkCatalog" \
    --conf "spark.sql.catalog.polylake.type=rest" \
    --conf "spark.sql.catalog.polylake.uri=${CATALOG_URI:-http://iceberg-rest:8181/}" \
    --conf "spark.sql.catalog.polylake.warehouse=${WAREHOUSE:-s3://warehouse/}" \
    --conf "spark.sql.catalog.polylake.io-impl=org.apache.iceberg.aws.s3.S3FileIO" \
    --conf "spark.sql.catalog.polylake.s3.endpoint=${S3_ENDPOINT:-http://minio:9000}" \
    --conf "spark.sql.catalog.polylake.s3.path-style-access=true" \
    --conf "spark.sql.catalog.polylake.s3.access-key-id=${AWS_ACCESS_KEY_ID:-minioadmin}" \
    --conf "spark.sql.catalog.polylake.s3.secret-access-key=${AWS_SECRET_ACCESS_KEY:-minioadmin}" \
    --conf "spark.sql.catalog.polylake.client.region=${AWS_REGION:-us-east-1}" \
    --conf "spark.sql.defaultCatalog=polylake"
}
