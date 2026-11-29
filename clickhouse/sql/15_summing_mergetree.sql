-- 15 SummingMergeTree (MarketPulse — дневная выручка по продавцу)
CREATE DATABASE IF NOT EXISTS demo;
DROP TABLE IF EXISTS demo.seller_daily;

CREATE TABLE demo.seller_daily
(
    day Date,
    seller_id UInt32,
    gmv Decimal(14, 2),
    orders UInt64
)
ENGINE = SummingMergeTree((gmv, orders))
ORDER BY (day, seller_id);

INSERT INTO demo.seller_daily VALUES
    ('2026-01-10', 1, 1000, 2),
    ('2026-01-10', 1, 500, 1),
    ('2026-01-10', 2, 200, 1),
    ('2026-01-11', 1, 300, 1);

SELECT * FROM demo.seller_daily ORDER BY day, seller_id;

OPTIMIZE TABLE demo.seller_daily FINAL;
SELECT * FROM demo.seller_daily ORDER BY day, seller_id;

-- Эквивалент без OPTIMIZE
SELECT day, seller_id, sum(gmv) AS gmv, sum(orders) AS orders
FROM demo.seller_daily
GROUP BY day, seller_id
ORDER BY day, seller_id;
