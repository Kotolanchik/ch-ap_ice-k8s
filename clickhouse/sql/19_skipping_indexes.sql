-- =============================================================================
-- 19_skipping_indexes.sql — data-skipping index (индекс пропуска гранул: bloom / minmax / ngram)
-- Зачем: ускорить фильтры по SKU/seller/тексту без смены ORDER BY.
-- Домен: MarketPulse / TransitPulse
-- =============================================================================


CREATE DATABASE IF NOT EXISTS polylake;

DROP TABLE IF EXISTS polylake.mp_click_events;

CREATE TABLE polylake.mp_click_events
(
    day Date,
    campaign_id UInt32,
    sku_id UInt64,
    seller_id UInt64,
    revenue Decimal(12, 2),
    comment String,
    INDEX idx_sku sku_id TYPE bloom_filter(0.01) GRANULARITY 4,
    INDEX idx_seller seller_id TYPE bloom_filter(0.01) GRANULARITY 4,
    INDEX idx_comment comment TYPE ngrambf_v1(3, 256, 2, 0) GRANULARITY 4,
    INDEX idx_day day TYPE minmax GRANULARITY 1
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(day)
ORDER BY (day, campaign_id, sku_id)
SETTINGS index_granularity = 8192;

INSERT INTO polylake.mp_click_events VALUES
    ('2026-05-01', 10, 10001, 501, 12.50, 'viewed product page'),
    ('2026-05-01', 10, 10002, 502, 8.00, 'refund requested later'),
    ('2026-05-02', 11, 10001, 501, 15.00, 'repeat click on sku 10001');

-- bloom по sku вне префикса ORDER BY (вторичный ускоритель)
EXPLAIN indexes = 1
SELECT sum(revenue)
FROM polylake.mp_click_events
WHERE sku_id = 10001;

-- ngram для подстроки
EXPLAIN indexes = 1
SELECT *
FROM polylake.mp_click_events
WHERE comment LIKE '%refund%';

-- minmax по day (в ключе, но иллюстрация EXPLAIN)
EXPLAIN indexes = 1
SELECT count()
FROM polylake.mp_click_events
WHERE day >= '2026-05-02';

SELECT
    name,
    type,
    expr
FROM system.data_skipping_indices
WHERE database = 'polylake' AND table = 'mp_click_events';