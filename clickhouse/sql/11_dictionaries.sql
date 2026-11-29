-- 11 Dictionaries (MarketPulse — категории SKU)
CREATE DATABASE IF NOT EXISTS demo;
DROP TABLE IF EXISTS demo.dim_categories;
DROP DICTIONARY IF EXISTS demo.dict_categories;

CREATE TABLE demo.dim_categories
(
    category_id UInt32,
    category_name String,
    vat_pct Float32
)
ENGINE = MergeTree
ORDER BY category_id;

INSERT INTO demo.dim_categories VALUES
    (1, 'electronics', 20),
    (2, 'fashion', 20),
    (3, 'grocery', 10),
    (4, 'books', 10);

CREATE DICTIONARY demo.dict_categories
(
    category_id UInt32,
    category_name String,
    vat_pct Float32
)
PRIMARY KEY category_id
SOURCE(CLICKHOUSE(DB 'demo' TABLE 'dim_categories'))
LAYOUT(FLAT())
LIFETIME(MIN 0 MAX 60);

SELECT
    dictGet('demo.dict_categories', 'category_name', toUInt64(1)) AS name,
    dictGet('demo.dict_categories', 'vat_pct', toUInt64(3)) AS vat;

-- Использование в запросе заказов
SELECT
    number % 4 + 1 AS category_id,
    dictGetString('demo.dict_categories', 'category_name', toUInt64(category_id)) AS category_name,
    count() AS orders
FROM numbers(1000)
GROUP BY category_id, category_name
ORDER BY category_id;
