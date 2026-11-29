-- =============================================================================
-- 18_data_types_demo.sql — типы данных ClickHouse (UUID, Decimal, Map, Array, Nested…)
-- Зачем: шпаргалка типов под домены PolyLake в одной таблице-витрине.
-- Домен: TransitPulse / MarketPulse / SensorGrid
-- =============================================================================


CREATE DATABASE IF NOT EXISTS polylake;

DROP TABLE IF EXISTS polylake.types_showcase;

CREATE TABLE polylake.types_showcase
(
    -- TransitPulse
    trip_id UUID,
    city_id UInt16,
    started_at DateTime64(3, 'UTC'),
    fare Decimal(12, 2),
    trip_status LowCardinality(String),

    -- MarketPulse
    order_id UInt64,
    channel Enum8('web' = 1, 'ios' = 2, 'android' = 3),
    tags Map(String, String),
    discount Nullable(Decimal(10, 2)),

    -- SensorGrid
    device_id UInt64,
    temp Float32,
    readings Array(Float32),
    humidity Nullable(Float32),
    meta Nested (
        sensor_id UInt32,
        value Float32
    )
)
ENGINE = MergeTree
ORDER BY (city_id, started_at, trip_id);

INSERT INTO polylake.types_showcase VALUES
(
    generateUUIDv4(),
    101,
    '2026-04-10 08:00:00.123',
    299.90,
    'completed',
    90001,
    'ios',
    map('campaign', 'spring', 'tier', 'gold'),
  NULL,
    7001,
    22.4,
    [22.1, 22.3, 22.4],
    48.5,
    [101, 102],
    [22.1, 48.0]
);

INSERT INTO polylake.types_showcase VALUES
(
    generateUUIDv4(),
    101,
    '2026-04-10 09:15:00.000',
    150.00,
    'cancelled',
    90002,
    'web',
    map('campaign', 'retarget'),
    15.00,
    7002,
    19.1,
    [19.0, 19.1],
    NULL,
    [201],
    [19.1]
);

-- Map / Enum / Nullable
SELECT
    channel,
    tags['campaign'] AS campaign,
    discount IS NULL AS no_discount,
    count() AS cnt
FROM polylake.types_showcase
GROUP BY channel, campaign, no_discount;

-- ARRAY JOIN vs вложенный массив
SELECT
    device_id,
    r AS temp_reading
FROM polylake.types_showcase
ARRAY JOIN readings AS r
WHERE device_id = 7001;

-- Nested как параллельные массивы
SELECT
    device_id,
    meta.sensor_id,
    meta.value
FROM polylake.types_showcase
ARRAY JOIN meta;