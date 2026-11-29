-- =============================================================================
-- 28_iceberg_read.sql — чтение Apache Iceberg из ClickHouse (MinIO path-style)
-- Зачем: federated read cold path после Spark/Trino write в s3://warehouse/
-- Предусловие: Spark SQL 01–03 + 00_seed (или Trino/Spark jobs).
-- Документация: docs/clickhouse/iceberg-read.md
--
-- ВАЖНО:
-- 1) URL = HTTP path-style http://minio:9000/<bucket>/<ns>/<table>/
--    «Голый» s3://… без endpoint → BAD_ARGUMENTS (Bucket or key name invalid).
-- 2) CH 24.8 iceberg reader НЕ поддерживает positional/equality deletes (MoR).
--    Читайте таблицы без delete-файлов (orders, clicks) или после rewrite/compaction.
-- =============================================================================

-- marketpulse.orders — append-only, без MoR deletes → работает «из коробки»
SELECT count() AS orders_cnt
FROM iceberg(
    'http://minio:9000/warehouse/marketpulse/orders/',
    'minioadmin',
    'minioadmin'
);

SELECT order_id, country, gmv_cents, status
FROM iceberg(
    'http://minio:9000/warehouse/marketpulse/orders/',
    'minioadmin',
    'minioadmin'
)
LIMIT 10;

-- clicks (тоже без deletes после seed)
SELECT count() AS clicks_cnt
FROM iceberg(
    'http://minio:9000/warehouse/marketpulse/clicks/',
    'minioadmin',
    'minioadmin'
);

-- Named collection на trips (см. minio_iceberg.xml) — может упасть на MoR deletes
-- после MERGE/DELETE из 07. Для demo используйте orders выше.
-- SET iceberg_engine_ignore_schema_evolution = 1;
-- SELECT count() FROM iceberg(minio_iceberg_trips);
