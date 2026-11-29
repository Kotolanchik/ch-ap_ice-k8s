-- =============================================================================
-- 13_mor_rewrite_for_ch.sql — workaround: MoR deletes → CH iceberg() read
-- Зачем: CH 24.8 НЕ читает positional/equality delete files (UNSUPPORTED_METHOD).
--
-- Путь A (предпочтительный): rewrite_data_files с delete-file-threshold.
--   По умолчанию Iceberg threshold = MAX_INT → deletes НЕ триггерят rewrite.
-- Путь B (fallback): CTAS serving-таблица copy-on-write без delete side-cars.
--
-- Предусловие: 01 + 00_seed + 07. После schema evolution (04) в CH:
--   SET iceberg_engine_ignore_schema_evolution = 1;
-- Docs: docs/clickhouse/iceberg-read.md
-- =============================================================================

-- ----- A) Rewrite исходной trips -----
SELECT 'before_rewrite' AS phase, content, count(*) AS n
FROM transitpulse.trips.files
GROUP BY content
ORDER BY content;

CALL system.rewrite_data_files(
  table => 'transitpulse.trips',
  strategy => 'binpack',
  options => map(
    'target-file-size-bytes', '134217728',
    'min-input-files', '1',
    'delete-file-threshold', '1',
    'rewrite-all', 'true'
  )
);

SELECT 'after_rewrite' AS phase, content, count(*) AS n
FROM transitpulse.trips.files
GROUP BY content
ORDER BY content;

SELECT count(*) AS trips_cnt FROM transitpulse.trips;

-- ----- B) Fallback CTAS (если A не убрал deletes для CH) -----
DROP TABLE IF EXISTS transitpulse.trips_ch_readable;
CREATE TABLE transitpulse.trips_ch_readable
USING iceberg
TBLPROPERTIES (
  'format-version' = '2',
  'write.delete.mode' = 'copy-on-write',
  'write.update.mode' = 'copy-on-write',
  'write.merge.mode' = 'copy-on-write'
)
AS SELECT * FROM transitpulse.trips;

SELECT count(*) AS readable_cnt FROM transitpulse.trips_ch_readable;
SELECT 'readable_files' AS phase, content, count(*) AS n
FROM transitpulse.trips_ch_readable.files
GROUP BY content;

-- ----- C) Проверка в ClickHouse (с хоста) -----
-- docker exec polylake-ch-01 clickhouse-client --multiquery -q "
-- SET iceberg_engine_ignore_schema_evolution = 1;
-- SELECT count() FROM iceberg('http://minio:9000/warehouse/transitpulse/trips/', 'minioadmin', 'minioadmin');
-- SELECT count() FROM iceberg('http://minio:9000/warehouse/transitpulse/trips_ch_readable/', 'minioadmin', 'minioadmin');
-- "
