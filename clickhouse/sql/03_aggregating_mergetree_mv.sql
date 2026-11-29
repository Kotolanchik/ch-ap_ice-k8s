-- 03 AggregatingMergeTree + MV (TransitPulse hourly revenue)
CREATE DATABASE IF NOT EXISTS demo;
DROP TABLE IF EXISTS demo.trips_raw;
DROP TABLE IF EXISTS demo.trips_hourly;
DROP VIEW IF EXISTS demo.mv_trips_hourly;

CREATE TABLE demo.trips_raw
(
    trip_id UInt64,
    route_id UInt32,
    started_at DateTime,
    fare Decimal(10, 2)
)
ENGINE = MergeTree
ORDER BY (route_id, started_at);

CREATE TABLE demo.trips_hourly
(
    hour DateTime,
    route_id UInt32,
    trips AggregateFunction(count, UInt64),
    fare_sum AggregateFunction(sum, Decimal(10, 2))
)
ENGINE = AggregatingMergeTree
ORDER BY (hour, route_id);

CREATE MATERIALIZED VIEW demo.mv_trips_hourly TO demo.trips_hourly AS
SELECT
    toStartOfHour(started_at) AS hour,
    route_id,
    countState(trip_id) AS trips,
    sumState(fare) AS fare_sum
FROM demo.trips_raw
GROUP BY hour, route_id;

INSERT INTO demo.trips_raw
SELECT number, number % 20, now() - INTERVAL (number % 5000) SECOND, 50 + number % 100
FROM numbers(5000);

SELECT
    hour,
    route_id,
    countMerge(trips) AS trips,
    sumMerge(fare_sum) AS fare_sum
FROM demo.trips_hourly
GROUP BY hour, route_id
ORDER BY fare_sum DESC
LIMIT 15;
