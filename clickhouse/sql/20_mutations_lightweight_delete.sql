-- =============================================================================
-- 20_mutations_lightweight_delete.sql — mutation (мутация) vs lightweight DELETE vs tombstone (флаг «удалено»)
-- Зачем: выбрать способ правки/удаления: фоновая мутация, быстрый DELETE или Replacing-флаг.
-- Домен: MarketPulse / SensorGrid
-- =============================================================================



CREATE DATABASE IF NOT EXISTS polylake;

DROP TABLE IF EXISTS polylake.mp_orders_mut;
DROP TABLE IF EXISTS polylake.mp_catalog_rmt;
DROP TABLE IF EXISTS polylake.sg_debug_rows;

CREATE TABLE polylake.mp_orders_mut
(
    order_id UInt64,
    status LowCardinality(String),
    amount Decimal(12, 2),
    created_at DateTime
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(created_at)
ORDER BY order_id;

INSERT INTO polylake.mp_orders_mut VALUES
    (1, 'paid', 100.00, '2026-01-15 10:00:00'),
    (2, 'paid', 200.00, '2026-01-16 11:00:00'),
    (3, 'pending', 50.00, '2026-01-16 12:00:00');

-- ALTER UPDATE (мутация) — фоновая перезапись
ALTER TABLE polylake.mp_orders_mut
    UPDATE status = 'refunded'
    WHERE order_id = 2;

SELECT 'after_mutation_submitted' AS step, order_id, status, amount
FROM polylake.mp_orders_mut
ORDER BY order_id;

SELECT mutation_id, command, is_done, latest_failed_part
FROM system.mutations
WHERE database = 'polylake' AND table = 'mp_orders_mut'
ORDER BY create_time DESC
LIMIT 3;

-- Soft delete через ReplacingMergeTree
CREATE TABLE polylake.mp_catalog_rmt
(
    sku_id UInt64,
    title String,
    is_deleted UInt8,
    version DateTime
)
ENGINE = ReplacingMergeTree(version)
ORDER BY sku_id;

INSERT INTO polylake.mp_catalog_rmt VALUES
    (100, 'Widget A', 0, '2026-02-01 09:00:00');

INSERT INTO polylake.mp_catalog_rmt VALUES
    (100, 'Widget A', 1, '2026-02-02 10:00:00');

SELECT sku_id, title, is_deleted, version
FROM polylake.mp_catalog_rmt
FINAL
WHERE is_deleted = 0;

-- Lightweight DELETE (нужна поддержка версии сервера)
CREATE TABLE polylake.sg_debug_rows
(
    device_id UInt64,
    ts DateTime,
    note String
)
ENGINE = MergeTree
ORDER BY (device_id, ts);

INSERT INTO polylake.sg_debug_rows VALUES
    (0, '2026-03-01 00:00:00', 'test'),
    (42, '2026-03-01 00:01:00', 'prod');

DELETE FROM polylake.sg_debug_rows WHERE device_id = 0;

-- apply_deleted_mask=0 → видеть строки, помеченные lightweight DELETE (для отладки)
SELECT device_id, note
FROM polylake.sg_debug_rows
SETTINGS apply_deleted_mask = 0;