"""Shared SparkSession builder for PolyLake Iceberg jobs (REST catalog + MinIO)."""

from __future__ import annotations

import os

from pyspark.sql import SparkSession


def build_spark(app_name: str = "polylake-spark") -> SparkSession:
    """Создать SparkSession с каталогом polylake (REST + S3/MinIO).

    Требует jars через spark-submit --packages (см. bin/run-job.sh) либо уже
    загруженный iceberg-spark-runtime + iceberg-aws-bundle в classpath.
    """
    catalog_uri = os.environ.get("CATALOG_URI", "http://iceberg-rest:8181/")
    warehouse = os.environ.get("WAREHOUSE", "s3://warehouse/")
    s3_endpoint = os.environ.get("S3_ENDPOINT", "http://minio:9000")
    access_key = os.environ.get("AWS_ACCESS_KEY_ID", "minioadmin")
    secret_key = os.environ.get("AWS_SECRET_ACCESS_KEY", "minioadmin")
    region = os.environ.get("AWS_REGION", "us-east-1")

    builder = (
        SparkSession.builder.appName(app_name)
        .config(
            "spark.sql.extensions",
            "org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions",
        )
        .config("spark.sql.catalog.polylake", "org.apache.iceberg.spark.SparkCatalog")
        .config("spark.sql.catalog.polylake.type", "rest")
        .config("spark.sql.catalog.polylake.uri", catalog_uri)
        .config("spark.sql.catalog.polylake.warehouse", warehouse)
        .config(
            "spark.sql.catalog.polylake.io-impl",
            "org.apache.iceberg.aws.s3.S3FileIO",
        )
        .config("spark.sql.catalog.polylake.s3.endpoint", s3_endpoint)
        .config("spark.sql.catalog.polylake.s3.path-style-access", "true")
        .config("spark.sql.catalog.polylake.s3.access-key-id", access_key)
        .config("spark.sql.catalog.polylake.s3.secret-access-key", secret_key)
        .config("spark.sql.catalog.polylake.client.region", region)
        .config("spark.sql.defaultCatalog", "polylake")
        .config("spark.hadoop.fs.s3a.endpoint", s3_endpoint)
        .config("spark.hadoop.fs.s3a.path.style.access", "true")
        .config("spark.hadoop.fs.s3a.access.key", access_key)
        .config("spark.hadoop.fs.s3a.secret.key", secret_key)
        .config(
            "spark.hadoop.fs.s3a.impl",
            "org.apache.hadoop.fs.s3a.S3AFileSystem",
        )
        .config(
            "spark.hadoop.fs.s3a.aws.credentials.provider",
            "org.apache.hadoop.fs.s3a.SimpleAWSCredentialsProvider",
        )
    )
    return builder.getOrCreate()
