-- B03: влияние TTL на parts (SensorGrid)
CREATE DATABASE IF NOT EXISTS bench;
DROP TABLE IF EXISTS bench.telemetry_ttl;

CREATE TABLE bench.telemetry_ttl
(
    device_id UInt64,
    ts DateTime,
    temperature Float32,
    payload String
)
ENGINE = MergeTree
PARTITION BY toYYYYMMDD(ts)
ORDER BY (device_id, ts)
TTL
    ts + INTERVAL 1 DAY DELETE WHERE temperature < -50,  -- брак сенсора
    ts + INTERVAL 7 DAY GROUP BY device_id
        SET temperature = avg(temperature), payload = '',
    ts + INTERVAL 30 DAY DELETE;

INSERT INTO bench.telemetry_ttl
SELECT
    number % 500 AS device_id,
    now() - INTERVAL (number % 40) DAY AS ts,
    15 + (number % 20) + if(number % 97 = 0, -80, 0) AS temperature,
    repeat('x', 64) AS payload
FROM numbers(50000);

SELECT
    partition,
    count() AS parts,
    sum(rows) AS rows,
    sum(bytes_on_disk) AS bytes_on_disk
FROM system.parts
WHERE database = 'bench' AND table = 'telemetry_ttl' AND active
GROUP BY partition
ORDER BY partition;

-- Принудительная материализация TTL (в проде делает merge)
ALTER TABLE bench.telemetry_ttl MATERIALIZE TTL;

OPTIMIZE TABLE bench.telemetry_ttl FINAL;

SELECT count() AS rows_after_ttl FROM bench.telemetry_ttl;

SELECT
    partition,
    sum(rows) AS rows,
    sum(bytes_on_disk) AS bytes_on_disk
FROM system.parts
WHERE database = 'bench' AND table = 'telemetry_ttl' AND active
GROUP BY partition
ORDER BY partition;
