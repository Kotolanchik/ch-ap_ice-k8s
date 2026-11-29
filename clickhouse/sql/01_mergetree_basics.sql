-- =============================================================================
-- 01_mergetree_basics.sql — MergeTree (базовый движок таблиц): PARTITION BY / ORDER BY
-- Зачем: понять ключ сортировки и партиции — основа всех движков семейства.
-- Домен: TransitPulse (поездки)
-- =============================================================================


CREATE DATABASE IF NOT EXISTS demo;

DROP TABLE IF EXISTS demo.tp_trips_mt;

CREATE TABLE demo.tp_trips_mt
(
    trip_id UUID,
    city_id UInt16,
    driver_id UInt64,
    rider_id UInt64,
    started_at DateTime,
    fare Decimal(10, 2),
    status LowCardinality(String)
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(started_at)
ORDER BY (city_id, started_at, trip_id)
SETTINGS index_granularity = 8192;

-- Сэмпл поездок (два месяца → две партиции)
INSERT INTO demo.tp_trips_mt VALUES
    (generateUUIDv4(), 1, 1001, 5001, '2026-01-10 08:15:00', 350.50, 'completed'),
    (generateUUIDv4(), 1, 1002, 5002, '2026-01-10 09:00:00', 220.00, 'completed'),
    (generateUUIDv4(), 2, 2001, 5100, '2026-01-11 12:30:00', 410.75, 'cancelled'),
    (generateUUIDv4(), 1, 1001, 5003, '2026-02-01 18:00:00', 190.00, 'completed'),
    (generateUUIDv4(), 3, 3001, 5200, '2026-02-05 07:45:00', 560.20, 'completed');

-- Pruning по партиции + префиксу ключа
SELECT
    city_id,
    count() AS trips,
    sum(fare) AS revenue
FROM demo.tp_trips_mt
WHERE city_id = 1
  AND started_at >= '2026-01-01'
  AND started_at < '2026-02-01'
GROUP BY city_id;

-- Какие партиции создались
SELECT
    partition,
    name,
    rows,
    bytes_on_disk
FROM system.parts
WHERE database = 'demo'
  AND table = 'tp_trips_mt'
  AND active
ORDER BY partition, name;

-- EXPLAIN: смотрим отсечение по ключу (версия-зависимо)
EXPLAIN indexes = 1
SELECT *
FROM demo.tp_trips_mt
WHERE city_id = 1
  AND started_at >= '2026-01-10'
  AND started_at < '2026-01-11';
