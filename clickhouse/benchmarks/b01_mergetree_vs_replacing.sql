-- B01: MergeTree vs ReplacingMergeTree (MarketPulse цены)
-- Цель: показать стоимость «последней версии» через FINAL / OPTIMIZE vs сырой MergeTree

CREATE DATABASE IF NOT EXISTS bench;
DROP TABLE IF EXISTS bench.prices_mt;
DROP TABLE IF EXISTS bench.prices_rmt;

CREATE TABLE bench.prices_mt
(
    sku_id UInt64,
    seller_id UInt32,
    price Decimal(12, 2),
    updated_at DateTime
)
ENGINE = MergeTree
ORDER BY (sku_id, seller_id, updated_at);

CREATE TABLE bench.prices_rmt
(
    sku_id UInt64,
    seller_id UInt32,
    price Decimal(12, 2),
    updated_at DateTime
)
ENGINE = ReplacingMergeTree(updated_at)
ORDER BY (sku_id, seller_id);

-- 100k версий: ~10k SKU × несколько обновлений
INSERT INTO bench.prices_mt
SELECT
    number % 10000 AS sku_id,
    number % 50 AS seller_id,
    100 + (number % 900) AS price,
    now() - INTERVAL (number % 86400) SECOND AS updated_at
FROM numbers(100000);

INSERT INTO bench.prices_rmt SELECT * FROM bench.prices_mt;

-- Без дедупа
SELECT count() AS mt_rows FROM bench.prices_mt;

-- С дедупом (может быть медленнее)
SELECT count() AS rmt_final_rows FROM bench.prices_rmt FINAL;

OPTIMIZE TABLE bench.prices_rmt FINAL;
SELECT count() AS rmt_after_optimize FROM bench.prices_rmt;

SELECT
    table,
    sum(rows) AS rows,
    sum(bytes_on_disk) AS bytes_on_disk
FROM system.parts
WHERE database = 'bench' AND table LIKE 'prices_%' AND active
GROUP BY table;
