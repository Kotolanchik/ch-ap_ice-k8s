-- 04 TTL DELETE (SensorGrid — удалить старую телеметрию)
CREATE DATABASE IF NOT EXISTS demo;
DROP TABLE IF EXISTS demo.telemetry_ttl_delete;

CREATE TABLE demo.telemetry_ttl_delete
(
    device_id UInt64,
    ts DateTime,
    temperature Float32
)
ENGINE = MergeTree
PARTITION BY toYYYYMMDD(ts)
ORDER BY (device_id, ts)
TTL ts + INTERVAL 7 DAY DELETE;

INSERT INTO demo.telemetry_ttl_delete
SELECT
    number % 100,
    now() - INTERVAL (number % 20) DAY,
    20 + number % 10
FROM numbers(2000);

SELECT count() AS before_ttl FROM demo.telemetry_ttl_delete;

ALTER TABLE demo.telemetry_ttl_delete MATERIALIZE TTL;
OPTIMIZE TABLE demo.telemetry_ttl_delete FINAL;

SELECT count() AS after_ttl FROM demo.telemetry_ttl_delete;
SELECT min(ts), max(ts) FROM demo.telemetry_ttl_delete;
