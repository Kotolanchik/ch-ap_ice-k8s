-- =============================================================================
-- 15_summing_mergetree.sql — SummingMergeTree (SMT — суммирование по ключу при merge)
-- Зачем: счётчики кликов/показов по SKU без тяжёлых GROUP BY на чтении.
-- Домен: MarketPulse
-- =============================================================================


CREATE DATABASE IF NOT EXISTS demo;

DROP VIEW IF EXISTS demo.mv_mp_sku_minute;
DROP TABLE IF EXISTS demo.mp_sku_minute;
DROP TABLE IF EXISTS demo.mp_events;

CREATE TABLE demo.mp_events
(
    ts DateTime,
    sku_id UInt64,
    event LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (sku_id, ts);

CREATE TABLE demo.mp_sku_minute
(
    minute DateTime,
    sku_id UInt64,
    clicks UInt64,
    impressions UInt64
)
ENGINE = SummingMergeTree((clicks, impressions))
PARTITION BY toYYYYMM(minute)
ORDER BY (sku_id, minute);

CREATE MATERIALIZED VIEW demo.mv_mp_sku_minute
TO demo.mp_sku_minute
AS
SELECT
    toStartOfMinute(ts) AS minute,
    sku_id,
    toUInt64(countIf(event = 'click')) AS clicks,
    toUInt64(countIf(event = 'impression')) AS impressions
FROM demo.mp_events
GROUP BY minute, sku_id;

INSERT INTO demo.mp_events VALUES
    ('2026-07-01 12:00:10', 1, 'impression'),
    ('2026-07-01 12:00:20', 1, 'impression'),
    ('2026-07-01 12:00:30', 1, 'click'),
    ('2026-07-01 12:00:40', 2, 'impression'),
    ('2026-07-01 12:01:05', 1, 'click');

-- Второй батч в ту же минуту — SMT досуммирует на merge
INSERT INTO demo.mp_events VALUES
    ('2026-07-01 12:00:50', 1, 'impression'),
    ('2026-07-01 12:00:55', 1, 'click');

SELECT
    minute,
    sku_id,
    clicks,
    impressions,
    if(impressions = 0, 0, clicks / impressions) AS ctr
FROM
(
    SELECT
        minute,
        sku_id,
        sum(clicks) AS clicks,
        sum(impressions) AS impressions
    FROM demo.mp_sku_minute
    GROUP BY minute, sku_id
)
ORDER BY minute, sku_id;

OPTIMIZE TABLE demo.mp_sku_minute FINAL;

SELECT 'after_optimize' AS stage, *
FROM demo.mp_sku_minute
ORDER BY sku_id, minute;
