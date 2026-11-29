-- =============================================================================
-- Data Vault 2.0 — Hubs (бизнес-ключи) TransitPulse
-- Hub: уникальный business key + hash key + load_dts + record_source
-- =============================================================================

CREATE DATABASE IF NOT EXISTS dv;

-- Hub Trip
CREATE TABLE IF NOT EXISTS dv.hub_trip
(
    hk_trip FixedString(32),          -- MD5 hex business key
    trip_id String,
    load_dts DateTime64(3),
    record_source LowCardinality(String)
)
ENGINE = ReplacingMergeTree(load_dts)
ORDER BY hk_trip;

-- Hub Vehicle
CREATE TABLE IF NOT EXISTS dv.hub_vehicle
(
    hk_vehicle FixedString(32),
    vehicle_id String,
    load_dts DateTime64(3),
    record_source LowCardinality(String)
)
ENGINE = ReplacingMergeTree(load_dts)
ORDER BY hk_vehicle;

-- Load hubs from raw (hash = lower(hex(MD5(key))))
INSERT INTO dv.hub_trip
SELECT
    lower(hex(MD5(trip_id))) AS hk_trip,
    trip_id,
    min(load_dts) AS load_dts,
    any(record_source) AS record_source
FROM dv_raw.tp_trip_events
GROUP BY trip_id;

INSERT INTO dv.hub_vehicle
SELECT
    lower(hex(MD5(vehicle_id))) AS hk_vehicle,
    vehicle_id,
    min(load_dts) AS load_dts,
    any(record_source) AS record_source
FROM dv_raw.tp_vehicles
GROUP BY vehicle_id;

-- Также vehicle keys, встретившиеся только в trip events
INSERT INTO dv.hub_vehicle
SELECT
    lower(hex(MD5(vehicle_id))),
    vehicle_id,
    min(load_dts),
    any(record_source)
FROM dv_raw.tp_trip_events
WHERE vehicle_id NOT IN (SELECT vehicle_id FROM dv.hub_vehicle)
GROUP BY vehicle_id;

SELECT 'hub_trip' AS tbl, count() AS rows FROM dv.hub_trip FINAL
UNION ALL
SELECT 'hub_vehicle', count() FROM dv.hub_vehicle FINAL;
