-- Iceberg DDL (Spark/Trino SQL dialect) — TransitPulse
-- CREATE SCHEMA IF NOT EXISTS transitpulse;

CREATE TABLE IF NOT EXISTS transitpulse.trips (
    trip_id STRING,
    route_id STRING,
    vehicle_id STRING,
    vehicle_type STRING,
    passenger_id STRING,
    origin_stop STRING,
    dest_stop STRING,
    started_at TIMESTAMP,
    ended_at TIMESTAMP,
    duration_min INT,
    fare_rub DECIMAL(12, 2),
    distance_km DOUBLE,
    status STRING
)
USING iceberg
PARTITIONED BY (days(started_at), route_id);
