-- 02 ReplacingMergeTree (MarketPulse SKU prices — last version wins)
CREATE DATABASE IF NOT EXISTS demo;
DROP TABLE IF EXISTS demo.sku_prices;

CREATE TABLE demo.sku_prices
(
    sku_id UInt64,
    seller_id UInt32,
    price Decimal(12, 2),
    updated_at DateTime
)
ENGINE = ReplacingMergeTree(updated_at)
ORDER BY (sku_id, seller_id);

INSERT INTO demo.sku_prices VALUES
    (1001, 7, 999.00, '2026-01-01 10:00:00'),
    (1001, 7, 949.00, '2026-01-02 12:00:00'),
    (1001, 7, 899.00, '2026-01-03 09:00:00'),
    (1002, 3, 150.00, '2026-01-01 10:00:00');

-- Без FINAL могут быть дубликаты
SELECT * FROM demo.sku_prices ORDER BY sku_id, updated_at;

-- С FINAL — актуальная цена
SELECT * FROM demo.sku_prices FINAL ORDER BY sku_id;

OPTIMIZE TABLE demo.sku_prices FINAL;
SELECT * FROM demo.sku_prices ORDER BY sku_id;
