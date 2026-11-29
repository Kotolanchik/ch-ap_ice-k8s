-- =============================================================================
-- 10_projections.sql — projection (проекция — альтернативный ORDER BY / агрегат)
-- Зачем: ускорить запросы «по водителю» без второй физической таблицы.
-- Домен: TransitPulse
-- =============================================================================


CREATE DATABASE IF NOT EXISTS demo;

DROP TABLE IF EXISTS demo.tp_trips_proj;

CREATE TABLE demo.tp_trips_proj
(
    trip_id UUID,
    city_id UInt16,
    driver_id UInt64,
    rider_id UInt64,
    ts DateTime,
    fare Decimal(10, 2),
    PROJECTION by_driver
    (
        SELECT
            trip_id,
            city_id,
            driver_id,
            rider_id,
            ts,
            fare
        ORDER BY (driver_id, ts)
    ),
    PROJECTION revenue_by_city_day
    (
        SELECT
            city_id,
            toDate(ts) AS day,
            sum(fare),
            count()
        GROUP BY city_id, day
    )
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (city_id, ts, trip_id);

INSERT INTO demo.tp_trips_proj
SELECT
    generateUUIDv4(),
    (number % 3) + 1 AS city_id,
    1000 + (number % 5) AS driver_id,
    5000 + number AS rider_id,
    toDateTime('2026-05-01 08:00:00') + number * 60,
    100 + (number % 50)
FROM numbers(100);

-- Запрос, выгодный для projection by_driver
SELECT
    driver_id,
    count() AS trips,
    sum(fare) AS revenue
FROM demo.tp_trips_proj
WHERE driver_id = 1002
  AND ts >= '2026-05-01'
  AND ts < '2026-05-02'
GROUP BY driver_id;

EXPLAIN indexes = 1
SELECT *
FROM demo.tp_trips_proj
WHERE driver_id = 1002
LIMIT 10;

-- Агрегат по городу/дню — кандидат на aggregate projection
SELECT
    city_id,
    toDate(ts) AS day,
    sum(fare) AS revenue,
    count() AS trips
FROM demo.tp_trips_proj
GROUP BY city_id, day
ORDER BY day, city_id;

-- Служебные поля part (версия-зависимо)
SELECT _part, _part_offset, trip_id, driver_id
FROM demo.tp_trips_proj
WHERE driver_id = 1001
LIMIT 5;

SELECT
    name,
    partition,
    rows
FROM system.projection_parts
WHERE database = 'demo'
  AND table = 'tp_trips_proj'
  AND active
LIMIT 20;
