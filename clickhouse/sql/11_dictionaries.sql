-- =============================================================================
-- 11_dictionaries.sql — dictionary (словарь — справочник в памяти)
-- Зачем: быстрый lookup SKU/category без JOIN на каждое событие клика.
-- Домен: MarketPulse
-- =============================================================================


CREATE DATABASE IF NOT EXISTS demo;

DROP TABLE IF EXISTS demo.mp_clicks;
DROP DICTIONARY IF EXISTS demo.sku_dict;
DROP DICTIONARY IF EXISTS demo.sku_by_shop;
DROP TABLE IF EXISTS demo.mp_shop_sku;
DROP TABLE IF EXISTS demo.mp_sku_dim;

CREATE TABLE demo.mp_sku_dim
(
    sku_id UInt64,
    sku_name String,
    category_id UInt32,
    category_name String,
    brand LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY sku_id;

INSERT INTO demo.mp_sku_dim VALUES
    (1, 'Wireless Mouse', 10, 'Peripherals', 'LogiTech'),
    (2, 'USB-C Hub',      10, 'Peripherals', 'Anker'),
    (3, 'Running Shoes',  20, 'Sport',       'Nike'),
    (4, 'Yoga Mat',       20, 'Sport',       'Decathlon');

CREATE DICTIONARY demo.sku_dict
(
    sku_id UInt64,
    sku_name String,
    category_id UInt32,
    category_name String,
    brand String
)
PRIMARY KEY sku_id
SOURCE(CLICKHOUSE(DB 'demo' TABLE 'mp_sku_dim'))
LAYOUT(HASHED())
LIFETIME(MIN 0 MAX 0);

-- complex_key: цена SKU в магазине
CREATE TABLE demo.mp_shop_sku
(
    shop_id UInt32,
    sku_code String,
    price Decimal(12, 2),
    is_active UInt8
)
ENGINE = MergeTree
ORDER BY (shop_id, sku_code);

INSERT INTO demo.mp_shop_sku VALUES
    (1, 'MOUSE-1', 29.99, 1),
    (1, 'HUB-2',   45.00, 1),
    (2, 'MOUSE-1', 27.50, 1);

CREATE DICTIONARY demo.sku_by_shop
(
    shop_id UInt32,
    sku_code String,
    price Decimal(12, 2),
    is_active UInt8
)
PRIMARY KEY shop_id, sku_code
SOURCE(CLICKHOUSE(DB 'demo' TABLE 'mp_shop_sku'))
LAYOUT(COMPLEX_KEY_HASHED())
LIFETIME(MIN 0 MAX 0);

CREATE TABLE demo.mp_clicks
(
    ts DateTime,
    sku_id UInt64,
    user_id UInt64
)
ENGINE = MergeTree
ORDER BY (sku_id, ts);

INSERT INTO demo.mp_clicks VALUES
    (now(), 1, 100),
    (now(), 1, 101),
    (now(), 3, 100),
    (now(), 99, 200);  -- неизвестный SKU

SYSTEM RELOAD DICTIONARY demo.sku_dict;
SYSTEM RELOAD DICTIONARY demo.sku_by_shop;

SELECT
    sku_id,
    dictGetOrDefault('demo.sku_dict', 'category_name', sku_id, 'UNKNOWN') AS category,
    dictGetOrDefault('demo.sku_dict', 'brand', sku_id, 'UNKNOWN') AS brand,
    count() AS clicks
FROM demo.mp_clicks
GROUP BY sku_id, category, brand
ORDER BY clicks DESC;

SELECT
    dictGet('demo.sku_by_shop', 'price', (toUInt32(1), 'MOUSE-1')) AS price_shop1,
    dictHas('demo.sku_by_shop', (toUInt32(1), 'MOUSE-1')) AS has_key;

SELECT
    name,
    status,
    element_count,
    bytes_allocated,
    last_exception
FROM system.dictionaries
WHERE database = 'demo';
