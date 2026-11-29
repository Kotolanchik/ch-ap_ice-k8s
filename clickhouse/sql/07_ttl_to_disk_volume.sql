-- =============================================================================
-- 07_ttl_to_disk_volume.sql — TTL TO DISK / TO VOLUME (tiered storage — горячий/холодный диск)
-- Зачем: свежие данные на fast disk, старые — на дешёвый; потом DELETE.
-- Домен: SensorGrid / MarketPulse
-- Полный runnable-прогон с проверкой system.parts: sql/30_ttl_to_cold_volume.sql
-- =============================================================================


CREATE DATABASE IF NOT EXISTS demo;

DROP TABLE IF EXISTS demo.sg_ttl_tiered;

-- Вариант A: storage_policy 'tiered' / 'hot_cold' из config.d/storage.xml
CREATE TABLE demo.sg_ttl_tiered
(
    device_id UInt64,
    ts DateTime,
    payload String,
    tier LowCardinality(String) DEFAULT 'hot'
)
ENGINE = MergeTree
PARTITION BY toYYYYMMDD(ts)
ORDER BY (device_id, ts)
TTL
    ts + INTERVAL 7 DAY TO VOLUME 'cold',
    ts + INTERVAL 180 DAY DELETE
SETTINGS storage_policy = 'tiered';

INSERT INTO demo.sg_ttl_tiered (device_id, ts, payload, tier) VALUES
    (1, now() - INTERVAL 1 DAY,  'fresh-payload', 'hot'),
    (1, now() - INTERVAL 30 DAY, 'aging-payload', 'cold_candidate'),
    (2, now() - INTERVAL 45 DAY, 'older-payload', 'cold_candidate');

SELECT 'rows' AS stage, device_id, ts, tier, length(payload) AS payload_len
FROM demo.sg_ttl_tiered
ORDER BY ts;

ALTER TABLE demo.sg_ttl_tiered MATERIALIZE TTL;
OPTIMIZE TABLE demo.sg_ttl_tiered FINAL;

-- В CH 24.x смотрим disk_name / min_time / max_time (move_ttl_info_* может отсутствовать)
SELECT
    name,
    disk_name,
    rows,
    bytes_on_disk,
    min_time,
    max_time
FROM system.parts
WHERE database = 'demo'
  AND table = 'sg_ttl_tiered'
  AND active
ORDER BY disk_name, min_time;

SELECT 'aged parts → disk_name=cold; fresh → default. См. также 30_ttl_to_cold_volume.sql' AS note;
