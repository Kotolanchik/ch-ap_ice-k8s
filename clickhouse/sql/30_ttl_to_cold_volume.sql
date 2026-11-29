-- =============================================================================
-- 30_ttl_to_cold_volume.sql — TTL TO VOLUME на реальный cold disk (hot_cold / tiered)
-- Зачем: доказать tiered storage — старые parts уезжают на disk_name=cold.
-- Домен: SensorGrid (IoT-телеметрия)
-- Предусловие: clickhouse/docker/config.d/storage.xml смонтирован (Compose).
-- Документация: docs/clickhouse/ttl-cold-volume.md
-- =============================================================================

CREATE DATABASE IF NOT EXISTS demo;

DROP TABLE IF EXISTS demo.sg_ttl_cold_volume;

-- storage_policy = 'hot_cold' (alias 'tiered' тоже есть в storage.xml)
CREATE TABLE demo.sg_ttl_cold_volume
(
    device_id UInt64,
    ts DateTime,
    metric LowCardinality(String),
    value Float64,
    payload String
)
ENGINE = MergeTree
PARTITION BY toYYYYMMDD(ts)   -- отдельные parts по дню → TTL move без смешения hot/cold
ORDER BY (device_id, ts)
TTL
    ts + INTERVAL 7 DAY TO VOLUME 'cold',
    ts + INTERVAL 365 DAY DELETE
SETTINGS storage_policy = 'hot_cold';

-- Свежие данные → остаются на hot (default)
INSERT INTO demo.sg_ttl_cold_volume
SELECT
    number % 3 + 1,
    now() - INTERVAL number HOUR,
    'temp',
    20 + number % 5,
    concat('fresh-', toString(number))
FROM numbers(5);

-- «Возраст» 14–30 дней → кандидат на cold volume
INSERT INTO demo.sg_ttl_cold_volume
SELECT
    number % 3 + 1,
    now() - INTERVAL (14 + number) DAY,
    'temp',
    18 + number % 7,
    concat('aged-', toString(number))
FROM numbers(8);

-- Ещё более старые (другая партиция-месяц, если пересекаем границу)
INSERT INTO demo.sg_ttl_cold_volume
SELECT
    99,
    now() - INTERVAL 45 DAY,
    'humidity',
    55.5,
    'very-old-payload';

SELECT 'before_ttl' AS stage, count() AS rows, min(ts) AS min_ts, max(ts) AS max_ts
FROM demo.sg_ttl_cold_volume;

-- Parts до MATERIALIZE TTL (ожидаем disk_name=default)
SELECT
    'before' AS stage,
    name,
    partition,
    disk_name,
    rows,
    bytes_on_disk,
    min_time,
    max_time
FROM system.parts
WHERE database = 'demo'
  AND table = 'sg_ttl_cold_volume'
  AND active
ORDER BY min_time;

-- Принудительно применить TTL move (не ждём фоновый merge)
ALTER TABLE demo.sg_ttl_cold_volume MATERIALIZE TTL;

-- OPTIMIZE помогает довести move/merge до конца на учебном объёме
OPTIMIZE TABLE demo.sg_ttl_cold_volume FINAL;

SELECT
    'after' AS stage,
    name,
    partition,
    disk_name,
    rows,
    bytes_on_disk,
    min_time,
    max_time
FROM system.parts
WHERE database = 'demo'
  AND table = 'sg_ttl_cold_volume'
  AND active
ORDER BY disk_name, min_time;

-- Сводка: сколько rows на hot vs cold
SELECT
    disk_name,
    count() AS parts,
    sum(rows) AS rows
FROM system.parts
WHERE database = 'demo'
  AND table = 'sg_ttl_cold_volume'
  AND active
GROUP BY disk_name
ORDER BY disk_name;

SELECT
    'Ожидание: aged parts → disk_name=cold; fresh → default (hot volume)' AS note;
