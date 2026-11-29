-- =============================================================================
-- Data Vault 2.0 — Satellites (описательные атрибуты + история)
-- Satellite load pattern (паттерн загрузки сателлита):
--   1) INSERT только дельту / новый снимок атрибутов
--   2) hashdiff сравнивает «изменилось ли содержимое»
--   3) ReplacingMergeTree(load_dts) или ORDER BY (hk, load_dts) хранит историю
--   4) Чтение «текущего»: FINAL / argMax / QUALIFY row_number
-- =============================================================================

CREATE DATABASE IF NOT EXISTS dv;

-- Атрибуты поездки (меняются: status, fare, ended_at)
CREATE TABLE IF NOT EXISTS dv.sat_trip_details
(
    hk_trip FixedString(32),
    load_dts DateTime64(3),
    record_source LowCardinality(String),
    hashdiff FixedString(32),
    status LowCardinality(String),
    fare_cents Int32,
    city_id UInt16,
    driver_id String,
    started_at DateTime64(3),
    ended_at Nullable(DateTime64(3))
)
ENGINE = ReplacingMergeTree(load_dts)
ORDER BY (hk_trip, load_dts);

-- Атрибуты ТС
CREATE TABLE IF NOT EXISTS dv.sat_vehicle_details
(
    hk_vehicle FixedString(32),
    load_dts DateTime64(3),
    record_source LowCardinality(String),
    hashdiff FixedString(32),
    plate String,
    model LowCardinality(String),
    capacity UInt16,
    city_id UInt16,
    active UInt8
)
ENGINE = ReplacingMergeTree(load_dts)
ORDER BY (hk_vehicle, load_dts);

-- Load sat_trip_details from raw (full refresh demo — в проде фильтр по watermark)
INSERT INTO dv.sat_trip_details
SELECT
    lower(hex(MD5(trip_id))) AS hk_trip,
    load_dts,
    record_source,
    lower(hex(MD5(concat(
        status, '|', toString(fare_cents), '|', toString(city_id), '|',
        driver_id, '|', toString(started_at), '|', ifNull(toString(ended_at), '')
    )))) AS hashdiff,
    status,
    fare_cents,
    city_id,
    driver_id,
    started_at,
    ended_at
FROM dv_raw.tp_trip_events;

INSERT INTO dv.sat_vehicle_details
SELECT
    lower(hex(MD5(vehicle_id))),
    load_dts,
    record_source,
    lower(hex(MD5(concat(
        plate, '|', model, '|', toString(capacity), '|',
        toString(city_id), '|', toString(active)
    )))),
    plate,
    model,
    capacity,
    city_id,
    active
FROM dv_raw.tp_vehicles;

-- Текущий снимок sat_trip (последний load_dts на hk)
SELECT
    hk_trip,
    argMax(status, load_dts) AS status,
    argMax(fare_cents, load_dts) AS fare_cents,
    max(load_dts) AS last_load
FROM dv.sat_trip_details
GROUP BY hk_trip
ORDER BY last_load DESC
LIMIT 10;

-- Симуляция изменения: новый статус поездки → новая строка satellite
INSERT INTO dv_raw.tp_trip_events
(
    load_dts, record_source, trip_id, vehicle_id, driver_id,
    city_id, status, fare_cents, started_at, ended_at, payload_json
)
VALUES
(
    now64(3), 'correction', 'trip-1', 'veh-1', 'drv-1',
    1, 'completed', 999, now64(3) - INTERVAL 2 HOUR, now64(3), '{"note":"fare-fix"}'
);

INSERT INTO dv.sat_trip_details
SELECT
    lower(hex(MD5(trip_id))),
    load_dts,
    record_source,
    lower(hex(MD5(concat(
        status, '|', toString(fare_cents), '|', toString(city_id), '|',
        driver_id, '|', toString(started_at), '|', ifNull(toString(ended_at), '')
    )))),
    status,
    fare_cents,
    city_id,
    driver_id,
    started_at,
    ended_at
FROM dv_raw.tp_trip_events
WHERE trip_id = 'trip-1' AND record_source = 'correction';

SELECT
    'sat history trip-1' AS note,
    load_dts,
    status,
    fare_cents,
    record_source
FROM dv.sat_trip_details
WHERE hk_trip = lower(hex(MD5('trip-1')))
ORDER BY load_dts;
