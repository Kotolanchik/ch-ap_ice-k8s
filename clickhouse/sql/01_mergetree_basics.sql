-- 01 MergeTree basics (TransitPulse trips)
CREATE DATABASE IF NOT EXISTS demo;
DROP TABLE IF EXISTS demo.trips_mt;

CREATE TABLE demo.trips_mt
(
    trip_id UInt64,
    route_id UInt32,
    started_at DateTime,
    fare Decimal(10, 2),
    status LowCardinality(String)
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(started_at)
ORDER BY (route_id, started_at, trip_id)
SETTINGS index_granularity = 8192;

INSERT INTO demo.trips_mt
SELECT
    number,
    number % 50,
    now() - INTERVAL (number % 10000) SECOND,
    40 + number % 200,
    ['completed', 'cancelled', 'disputed'][1 + number % 3]
FROM numbers(1000);

SELECT route_id, count() AS trips, sum(fare) AS revenue
FROM demo.trips_mt
GROUP BY route_id
ORDER BY trips DESC
LIMIT 10;

SELECT partition, name, rows, bytes_on_disk
FROM system.parts
WHERE database = 'demo' AND table = 'trips_mt' AND active
ORDER BY partition;
