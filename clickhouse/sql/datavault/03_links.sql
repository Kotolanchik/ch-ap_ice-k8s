-- =============================================================================
-- Data Vault 2.0 — Links (связи) TransitPulse
-- Link: hash of concatenated hub keys + load metadata
-- =============================================================================

CREATE DATABASE IF NOT EXISTS dv;

CREATE TABLE IF NOT EXISTS dv.link_trip_vehicle
(
    hk_trip_vehicle FixedString(32),
    hk_trip FixedString(32),
    hk_vehicle FixedString(32),
    load_dts DateTime64(3),
    record_source LowCardinality(String)
)
ENGINE = ReplacingMergeTree(load_dts)
ORDER BY hk_trip_vehicle;

INSERT INTO dv.link_trip_vehicle
SELECT
    lower(hex(MD5(concat(trip_id, '||', vehicle_id)))) AS hk_trip_vehicle,
    lower(hex(MD5(trip_id))) AS hk_trip,
    lower(hex(MD5(vehicle_id))) AS hk_vehicle,
    min(load_dts) AS load_dts,
    any(record_source) AS record_source
FROM dv_raw.tp_trip_events
GROUP BY trip_id, vehicle_id;

SELECT
    'link_trip_vehicle' AS tbl,
    count() AS rows
FROM dv.link_trip_vehicle FINAL;

-- Пример: trip → vehicle через link + hubs
SELECT
    ht.trip_id,
    hv.vehicle_id,
    l.load_dts
FROM dv.link_trip_vehicle AS l FINAL
INNER JOIN dv.hub_trip AS ht FINAL ON l.hk_trip = ht.hk_trip
INNER JOIN dv.hub_vehicle AS hv FINAL ON l.hk_vehicle = hv.hk_vehicle
ORDER BY ht.trip_id
LIMIT 20;
