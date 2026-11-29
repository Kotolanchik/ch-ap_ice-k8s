-- =============================================================================
-- 27_joins_array_join.sql — JOIN-алгоритмы и ARRAY JOIN (разворот массива в строки)
-- Зачем: связать справочник SKU и развернуть readings[] в плоские точки.
-- Домен: SensorGrid / MarketPulse
-- =============================================================================


CREATE DATABASE IF NOT EXISTS polylake;

DROP TABLE IF EXISTS polylake.sg_device_batches;
DROP TABLE IF EXISTS polylake.mp_sku_dim;

CREATE TABLE polylake.sg_device_batches
(
    batch_id UInt64,
    device_id UInt64,
    ts DateTime,
    readings Array(Float32)
)
ENGINE = MergeTree
ORDER BY (device_id, ts);

CREATE TABLE polylake.mp_sku_dim
(
    sku_id UInt64,
    category LowCardinality(String),
    title String
)
ENGINE = MergeTree
ORDER BY sku_id;

INSERT INTO polylake.sg_device_batches VALUES
    (1, 5001, '2026-11-01 10:00:00', [20.1, 20.2, 20.3]),
    (2, 5002, '2026-11-01 10:00:00', [18.5, 18.7]);

INSERT INTO polylake.mp_sku_dim VALUES
    (10001, 'electronics', 'Phone case'),
    (10002, 'home', 'Lamp');

CREATE TABLE IF NOT EXISTS polylake.mp_click_facts
(
    sku_id UInt64,
    clicks UInt32
)
ENGINE = MergeTree
ORDER BY sku_id;

INSERT INTO polylake.mp_click_facts VALUES
    (10001, 120),
    (10002, 45),
    (10003, 10);

-- ARRAY JOIN: одна строка → несколько измерений
SELECT
    device_id,
    ts,
    reading,
    reading_index
FROM polylake.sg_device_batches
ARRAY JOIN
    readings AS reading,
    arrayEnumerate(readings) AS reading_index
WHERE device_id = 5001
ORDER BY reading_index;

-- LEFT JOIN справочника (hash по умолчанию на современных версиях)
SELECT
    f.sku_id,
    d.category,
    d.title,
    f.clicks
FROM polylake.mp_click_facts AS f
LEFT JOIN polylake.mp_sku_dim AS d ON f.sku_id = d.sku_id
ORDER BY f.sku_id
SETTINGS join_algorithm = 'hash';

-- Полуструктурированный explode + агрегат
SELECT
    device_id,
    avg(reading) AS avg_reading
FROM polylake.sg_device_batches
ARRAY JOIN readings AS reading
GROUP BY device_id
ORDER BY device_id;