-- =============================================================================
-- 23_backup_restore.sql — BACKUP / RESTORE (нужен disk/S3 в конфиге)
-- Домен: MarketPulse (витрина заказов)
-- Документация: docs/clickhouse/backups.md
-- На локальном single-node: если BACKUP недоступен — блоки ниже упадут с ошибкой;
--   создание таблицы и INSERT остаются валидными.
-- =============================================================================

CREATE DATABASE IF NOT EXISTS polylake;

DROP TABLE IF EXISTS polylake.mp_backup_sample;

CREATE TABLE polylake.mp_backup_sample
(
    order_id UInt64,
    amount Decimal(12, 2),
    created_at DateTime
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(created_at)
ORDER BY order_id;

INSERT INTO polylake.mp_backup_sample VALUES
    (1001, 99.90, '2026-08-01 10:00:00'),
    (1002, 149.00, '2026-08-02 11:00:00');

-- ----- Требуется объектное хранилище S3 (Simple Storage Service) / MinIO в конфиге -----
-- Раскомментируйте на стенде с BACKUP disk или подставьте свой Disk('backups', ...)

-- BACKUP TABLE polylake.mp_backup_sample
--     TO Disk('backups', 'polylake/mp_backup_sample_full.zip');

-- BACKUP TABLE polylake.mp_backup_sample
--     TO S3(
--         'http://minio:9000/clickhouse-backups/polylake/mp_backup_sample/',
--         'minioadmin',
--         'minioadmin'
--     );

-- RESTORE TABLE polylake.mp_backup_sample AS polylake.mp_backup_sample_restored
--     FROM Disk('backups', 'polylake/mp_backup_sample_full.zip');

-- Инкремент (пример синтаксиса):
-- BACKUP TABLE polylake.mp_backup_sample TO S3('http://minio:9000/.../inc2/', '...', '...')
--     SETTINGS base_backup = S3('http://minio:9000/.../full/', '...', '...');

SELECT
    database,
    table,
    sum(rows) AS rows,
    formatReadableSize(sum(bytes_on_disk)) AS size
FROM system.parts
WHERE database = 'polylake' AND table = 'mp_backup_sample' AND active
GROUP BY database, table;