-- B02: Materialized View vs Projection (TransitPulse агрегаты по часу)
CREATE DATABASE IF NOT EXISTS bench;
DROP TABLE IF EXISTS bench.trips_raw;
DROP TABLE IF EXISTS bench.trips_by_hour_mv;
DROP TABLE IF EXISTS bench.trips_with_proj;

CREATE TABLE bench.trips_raw
(
    trip_id UInt64,
    route_id UInt32,
    started_at DateTime,
    fare Decimal(10, 2)
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(started_at)
ORDER BY (route_id, started_at);

CREATE TABLE bench.trips_by_hour_mv
(
    hour DateTime,
    route_id UInt32,
    trips AggregateFunction(count, UInt64),
    fare_sum AggregateFunction(sum, Decimal(10, 2))
)
ENGINE = AggregatingMergeTree
ORDER BY (hour, route_id);

CREATE MATERIALIZED VIEW IF NOT EXISTS bench.mv_trips_hour TO bench.trips_by_hour_mv AS
SELECT
    toStartOfHour(started_at) AS hour,
    route_id,
    countState(trip_id) AS trips,
    sumState(fare) AS fare_sum
FROM bench.trips_raw
GROUP BY hour, route_id;

CREATE TABLE bench.trips_with_proj
(
    trip_id UInt64,
    route_id UInt32,
    started_at DateTime,
    fare Decimal(10, 2),
    PROJECTION proj_by_hour
    (
        SELECT
            toStartOfHour(started_at) AS hour,
            route_id,
            count(),
            sum(fare)
        GROUP BY hour, route_id
    )
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(started_at)
ORDER BY (route_id, started_at);

INSERT INTO bench.trips_raw
SELECT
    number AS trip_id,
    number % 200 AS route_id,
    now() - INTERVAL (number % 100000) SECOND AS started_at,
    50 + (number % 200) AS fare
FROM numbers(200000);

INSERT INTO bench.trips_with_proj SELECT * FROM bench.trips_raw;

-- Запрос через MV
SELECT
    hour,
    route_id,
    countMerge(trips) AS trips,
    sumMerge(fare_sum) AS fare_sum
FROM bench.trips_by_hour_mv
GROUP BY hour, route_id
ORDER BY trips DESC
LIMIT 10;

-- Запрос с projection (ClickHouse может выбрать proj_by_hour)
SELECT
    toStartOfHour(started_at) AS hour,
    route_id,
    count() AS trips,
    sum(fare) AS fare_sum
FROM bench.trips_with_proj
GROUP BY hour, route_id
ORDER BY trips DESC
LIMIT 10;

-- Подсказка для EXPLAIN
EXPLAIN indexes = 1
SELECT
    toStartOfHour(started_at) AS hour,
    route_id,
    count(),
    sum(fare)
FROM bench.trips_with_proj
GROUP BY hour, route_id;
