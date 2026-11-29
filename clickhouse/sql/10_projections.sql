-- 10 Projections (TransitPulse — альтернатива MV для агрегатов)
CREATE DATABASE IF NOT EXISTS demo;
DROP TABLE IF EXISTS demo.trips_proj;

CREATE TABLE demo.trips_proj
(
    trip_id UInt64,
    route_id UInt32,
    started_at DateTime,
    fare Decimal(10, 2),
    PROJECTION by_route_day
    (
        SELECT
            route_id,
            toDate(started_at) AS day,
            count(),
            sum(fare)
        GROUP BY route_id, day
    )
)
ENGINE = MergeTree
ORDER BY (started_at, trip_id);

INSERT INTO demo.trips_proj
SELECT number, number % 30, now() - INTERVAL (number % 8000) SECOND, 40 + number % 100
FROM numbers(20000);

-- ClickHouse может использовать projection
SELECT
    route_id,
    toDate(started_at) AS day,
    count() AS trips,
    sum(fare) AS revenue
FROM demo.trips_proj
GROUP BY route_id, day
ORDER BY revenue DESC
LIMIT 10;

EXPLAIN indexes = 1
SELECT route_id, toDate(started_at) AS day, count(), sum(fare)
FROM demo.trips_proj
GROUP BY route_id, day;
