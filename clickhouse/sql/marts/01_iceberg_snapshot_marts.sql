-- =============================================================================
-- Marts: staging + serving витрины из Iceberg snapshot (TransitPulse / MarketPulse)
-- Используется DAG iceberg_snapshot_to_ch_marts / reload_marts_from_snapshot
-- и scripts/demo-snapshot-reload.*
-- =============================================================================

CREATE DATABASE IF NOT EXISTS staging;
CREATE DATABASE IF NOT EXISTS marts;

-- Staging: копия среза Iceberg (перезаписывается при reload)
CREATE TABLE IF NOT EXISTS staging.tp_trips_snap
(
    trip_id String,
    vehicle_id String,
    city_id UInt16,
    status LowCardinality(String),
    fare_cents Int32,
    started_at DateTime64(3),
    snapshot_id String,
    loaded_at DateTime64(3) DEFAULT now64(3)
)
ENGINE = MergeTree
ORDER BY (city_id, trip_id);

CREATE TABLE IF NOT EXISTS staging.mp_orders_snap
(
    order_id String,
    country LowCardinality(String),
    gmv_cents Int64,
    status LowCardinality(String),
    snapshot_id String,
    loaded_at DateTime64(3) DEFAULT now64(3)
)
ENGINE = MergeTree
ORDER BY (country, order_id);

-- Serving mart для BI (Metabase)
CREATE TABLE IF NOT EXISTS marts.tp_trips_daily
(
    trip_day Date,
    city_id UInt16,
    trips UInt64,
    gmv_cents Int64,
    cancelled UInt64,
    snapshot_id String,
    loaded_at DateTime64(3) DEFAULT now64(3)
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (trip_day, city_id);

CREATE TABLE IF NOT EXISTS marts.mp_orders_by_country
(
    country LowCardinality(String),
    orders UInt64,
    gmv_cents Int64,
    snapshot_id String,
    loaded_at DateTime64(3) DEFAULT now64(3)
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY country;

-- Demo seed (если Iceberg ещё пуст — витрина всё равно открывается в Metabase)
TRUNCATE TABLE IF EXISTS staging.tp_trips_snap;
TRUNCATE TABLE IF EXISTS marts.tp_trips_daily;

INSERT INTO staging.tp_trips_snap
(trip_id, vehicle_id, city_id, status, fare_cents, started_at, snapshot_id)
SELECT
    concat('demo-trip-', toString(number + 1)),
    concat('veh-', toString(1 + number % 3)),
    1 + number % 2,
    if(number % 5 = 0, 'cancelled', 'completed'),
    400 + number * 50,
    now64(3) - INTERVAL number DAY,
    'seed-local'
FROM numbers(20);

INSERT INTO marts.tp_trips_daily
SELECT
    toDate(started_at) AS trip_day,
    city_id,
    count() AS trips,
    sum(fare_cents) AS gmv_cents,
    countIf(status = 'cancelled') AS cancelled,
    any(snapshot_id) AS snapshot_id,
    now64(3)
FROM staging.tp_trips_snap
GROUP BY trip_day, city_id;

SELECT 'marts.tp_trips_daily' AS tbl, count() AS rows FROM marts.tp_trips_daily;
