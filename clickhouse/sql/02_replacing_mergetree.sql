-- =============================================================================
-- 02_replacing_mergetree.sql — ReplacingMergeTree (RMT — дедуп по ключу сортировки)
-- Зачем: хранить актуальную версию строки (заказ) без ручного UPDATE.
-- Домен: MarketPulse (заказы)
-- =============================================================================


CREATE DATABASE IF NOT EXISTS demo;

DROP TABLE IF EXISTS demo.mp_orders_rmt;

CREATE TABLE demo.mp_orders_rmt
(
    order_id UInt64,
    seller_id UInt32,
    status LowCardinality(String),
    amount Decimal(12, 2),
    updated_at DateTime
)
ENGINE = ReplacingMergeTree(updated_at)
PARTITION BY toYYYYMM(updated_at)
ORDER BY order_id;

-- Две версии одного заказа + ещё один заказ
INSERT INTO demo.mp_orders_rmt VALUES
    (10001, 42, 'created',   1500.00, '2026-03-01 10:00:00'),
    (10001, 42, 'paid',      1500.00, '2026-03-01 10:05:00'),
    (10001, 42, 'shipped',   1500.00, '2026-03-01 18:00:00'),
    (10002, 7,  'created',    320.50, '2026-03-01 11:00:00');

-- Без FINAL видны все версии (до merge)
SELECT 'without_final' AS mode, order_id, status, updated_at
FROM demo.mp_orders_rmt
ORDER BY order_id, updated_at;

-- FINAL — «как после merge» (дорого на больших таблицах)
SELECT 'with_final' AS mode, order_id, status, amount, updated_at
FROM demo.mp_orders_rmt
FINAL
ORDER BY order_id;

-- Идиоматичная альтернатива FINAL: argMax
-- (алиас updated_at нельзя — конфликт с аргументом argMax → ILLEGAL_AGGREGATION)
SELECT
    order_id,
    argMax(status, updated_at) AS status,
    argMax(amount, updated_at) AS amount,
    max(updated_at) AS last_updated
FROM demo.mp_orders_rmt
GROUP BY order_id
ORDER BY order_id;

-- Принудительный merge (только для демо!)
OPTIMIZE TABLE demo.mp_orders_rmt FINAL;

SELECT 'after_optimize' AS mode, *
FROM demo.mp_orders_rmt
ORDER BY order_id;
