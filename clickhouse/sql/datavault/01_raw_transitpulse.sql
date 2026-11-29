-- =============================================================================
-- Data Vault 2.0 — слой RAW (staging) для TransitPulse
-- TransitPulse: домен мобильности (поездки, ТС, остановки).
-- Паттерн: append-only сырьё → hubs / links / satellites (см. 02–04).
-- =============================================================================

CREATE DATABASE IF NOT EXISTS dv_raw;
CREATE DATABASE IF NOT EXISTS dv;

-- Сырые события поездок (как пришли из генератора / Kafka / файла)
CREATE TABLE IF NOT EXISTS dv_raw.tp_trip_events
(
    load_dts DateTime64(3) DEFAULT now64(3),
    record_source LowCardinality(String) DEFAULT 'generator',
    trip_id String,
    vehicle_id String,
    driver_id String,
    city_id UInt16,
    status LowCardinality(String),
    fare_cents Int32,
    started_at DateTime64(3),
    ended_at Nullable(DateTime64(3)),
    payload_json String
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(load_dts)
ORDER BY (trip_id, load_dts);

-- Сырой справочник ТС
CREATE TABLE IF NOT EXISTS dv_raw.tp_vehicles
(
    load_dts DateTime64(3) DEFAULT now64(3),
    record_source LowCardinality(String) DEFAULT 'generator',
    vehicle_id String,
    plate String,
    model LowCardinality(String),
    capacity UInt16,
    city_id UInt16,
    active UInt8
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(load_dts)
ORDER BY (vehicle_id, load_dts);

-- Seed (идемпотентный демо-набор)
INSERT INTO dv_raw.tp_vehicles
SELECT now64(3), 'seed',
    concat('veh-', toString(number + 1)),
    concat('A', toString(100 + number)),
    if(number % 2 = 0, 'Bus-12', 'Van-7'),
    20 + number * 2,
    1 + number % 3,
    1
FROM numbers(5)
WHERE NOT EXISTS (SELECT 1 FROM dv_raw.tp_vehicles LIMIT 1);

INSERT INTO dv_raw.tp_trip_events
SELECT
    now64(3),
    'seed',
    concat('trip-', toString(number + 1)),
    concat('veh-', toString(1 + number % 5)),
    concat('drv-', toString(1 + number % 3)),
    1 + number % 3,
    if(number % 4 = 0, 'cancelled', 'completed'),
    500 + number * 37,
    now64(3) - INTERVAL (number + 1) HOUR,
    now64(3) - INTERVAL number HOUR,
    concat('{"note":"seed-", "n":', toString(number), '}')
FROM numbers(12)
WHERE NOT EXISTS (SELECT 1 FROM dv_raw.tp_trip_events LIMIT 1);

SELECT 'dv_raw.tp_trip_events' AS tbl, count() AS rows FROM dv_raw.tp_trip_events
UNION ALL
SELECT 'dv_raw.tp_vehicles', count() FROM dv_raw.tp_vehicles;
