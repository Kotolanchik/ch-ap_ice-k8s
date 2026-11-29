-- 06 TTL GROUP BY ... SET (агрегация старых строк вместо удаления)
CREATE DATABASE IF NOT EXISTS demo;
DROP TABLE IF EXISTS demo.telemetry_ttl_rollup;

CREATE TABLE demo.telemetry_ttl_rollup
(
    device_id UInt64,
    ts DateTime,
    temperature Float32,
    samples UInt32
)
ENGINE = MergeTree
ORDER BY (device_id, ts)
TTL ts + INTERVAL 3 DAY GROUP BY device_id
    SET
        ts = min(ts),
        temperature = avg(temperature),
        samples = sum(samples);

INSERT INTO demo.telemetry_ttl_rollup
SELECT
    number % 10 AS device_id,
    now() - INTERVAL (5 + number % 3) DAY AS ts,
    15 + number % 20 AS temperature,
    1 AS samples
FROM numbers(100);

SELECT device_id, count() AS rows_before FROM demo.telemetry_ttl_rollup GROUP BY device_id ORDER BY device_id;

ALTER TABLE demo.telemetry_ttl_rollup MATERIALIZE TTL;
OPTIMIZE TABLE demo.telemetry_ttl_rollup FINAL;

SELECT * FROM demo.telemetry_ttl_rollup ORDER BY device_id;
