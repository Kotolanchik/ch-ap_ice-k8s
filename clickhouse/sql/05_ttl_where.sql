-- 05 TTL DELETE WHERE (SensorGrid — удалить только брак сенсора)
CREATE DATABASE IF NOT EXISTS demo;
DROP TABLE IF EXISTS demo.telemetry_ttl_where;

CREATE TABLE demo.telemetry_ttl_where
(
    device_id UInt64,
    ts DateTime,
    temperature Float32,
    quality LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (device_id, ts)
TTL ts + INTERVAL 1 DAY DELETE WHERE quality = 'bad' OR temperature < -40;

INSERT INTO demo.telemetry_ttl_where VALUES
    (1, now() - INTERVAL 2 DAY, 22, 'ok'),
    (1, now() - INTERVAL 2 DAY, -80, 'bad'),
    (2, now() - INTERVAL 2 DAY, 18, 'ok'),
    (2, now() - INTERVAL 3 DAY, -50, 'bad');

ALTER TABLE demo.telemetry_ttl_where MATERIALIZE TTL;
OPTIMIZE TABLE demo.telemetry_ttl_where FINAL;

SELECT * FROM demo.telemetry_ttl_where ORDER BY device_id, ts;
