-- 07 TTL TO DISK / TO VOLUME (SensorGrid hot→cold)
-- Требует storage policy hot_cold из clickhouse/docker/config.d/storage.xml
CREATE DATABASE IF NOT EXISTS demo;
DROP TABLE IF EXISTS demo.telemetry_ttl_volume;

CREATE TABLE demo.telemetry_ttl_volume
(
    device_id UInt64,
    ts DateTime,
    temperature Float32,
    payload String
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (device_id, ts)
TTL
    ts + INTERVAL 7 DAY TO VOLUME 'cold',
    ts + INTERVAL 90 DAY DELETE
SETTINGS storage_policy = 'hot_cold';

INSERT INTO demo.telemetry_ttl_volume
SELECT
    number % 50,
    now() - INTERVAL (number % 60) DAY,
    20 + number % 5,
    repeat('p', 32)
FROM numbers(1000);

SELECT
    partition,
    disk_name,
    sum(rows) AS rows,
    sum(bytes_on_disk) AS bytes_on_disk
FROM system.parts
WHERE database = 'demo' AND table = 'telemetry_ttl_volume' AND active
GROUP BY partition, disk_name
ORDER BY partition, disk_name;

-- Принудительно применить TTL (перемещение на cold)
ALTER TABLE demo.telemetry_ttl_volume MATERIALIZE TTL;
