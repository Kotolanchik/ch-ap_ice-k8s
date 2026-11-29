-- =============================================================================
-- 04_ttl_delete.sql — TTL DELETE (Time To Live — срок жизни строк): автоудаление
-- Зачем: raw-телеметрию не хранить вечно; экономия диска.
-- Домен: SensorGrid
-- =============================================================================


CREATE DATABASE IF NOT EXISTS demo;

DROP TABLE IF EXISTS demo.sg_ttl_delete;

CREATE TABLE demo.sg_ttl_delete
(
    device_id UInt64,
    ts DateTime,
    temp Float32,
    humidity Float32
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (device_id, ts)
TTL ts + INTERVAL 90 DAY DELETE;

-- Свежие и «протухшие» строки (относительно now())
INSERT INTO demo.sg_ttl_delete VALUES
    (1, now() - INTERVAL 10 DAY,  22.0, 40.0),
    (1, now() - INTERVAL 100 DAY, 21.0, 41.0),
    (2, now() - INTERVAL 200 DAY, 19.5, 55.0),
    (2, now() - INTERVAL 1 DAY,   23.0, 38.0);

SELECT 'before_ttl' AS stage, count() AS rows, min(ts) AS min_ts, max(ts) AS max_ts
FROM demo.sg_ttl_delete;

-- Принудительно применить TTL (в проде чаще дожидаются merge)
ALTER TABLE demo.sg_ttl_delete MATERIALIZE TTL;

-- Иногда нужен OPTIMIZE, чтобы merge реально прошёл на маленьком демо
OPTIMIZE TABLE demo.sg_ttl_delete FINAL;

SELECT 'after_ttl' AS stage, device_id, ts, temp
FROM demo.sg_ttl_delete
ORDER BY device_id, ts;

-- Диагностика TTL на parts
SELECT
    name,
    rows,
    delete_ttl_info_min,
    delete_ttl_info_max
FROM system.parts
WHERE database = 'demo'
  AND table = 'sg_ttl_delete'
  AND active;
