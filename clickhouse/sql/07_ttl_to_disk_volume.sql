-- =============================================================================
-- 07_ttl_to_disk_volume.sql — TTL TO DISK / TO VOLUME
-- Домен: SensorGrid / MarketPulse tiered storage
-- Документация: docs/clickhouse/ttl-complete.md
--
-- ВАЖНО: требует storage_policy 'tiered' в config ClickHouse (hot/cold disks).
-- На чистом Compose без policy этот скрипт покажет идею схемы и fallback-комментарии.
-- =============================================================================

CREATE DATABASE IF NOT EXISTS demo;

DROP TABLE IF EXISTS demo.sg_ttl_tiered;

-- Вариант A: если policy 'tiered' настроена
-- CREATE TABLE demo.sg_ttl_tiered (...)
-- ENGINE = MergeTree
-- PARTITION BY toYYYYMM(ts)
-- ORDER BY (device_id, ts)
-- TTL
--     ts + INTERVAL 7 DAY TO VOLUME 'cold',
--     ts + INTERVAL 180 DAY DELETE
-- SETTINGS storage_policy = 'tiered';

-- Вариант B (самодостаточный демо-стенд без tiered): эмулируем колонкой + DELETE TTL
CREATE TABLE demo.sg_ttl_tiered
(
    device_id UInt64,
    ts DateTime,
    payload String,
    tier LowCardinality(String) DEFAULT 'hot'
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (device_id, ts)
TTL ts + INTERVAL 180 DAY DELETE;

INSERT INTO demo.sg_ttl_tiered (device_id, ts, payload, tier) VALUES
    (1, now() - INTERVAL 1 DAY,  'fresh-payload', 'hot'),
    (1, now() - INTERVAL 30 DAY, 'aging-payload', 'cold_candidate'),
    (2, now() - INTERVAL 200 DAY, 'expired', 'cold_candidate');

SELECT 'rows' AS stage, device_id, ts, tier, length(payload) AS payload_len
FROM demo.sg_ttl_tiered
ORDER BY ts;

-- Когда появится storage_policy, раскомментируйте:
-- ALTER TABLE demo.sg_ttl_tiered MODIFY TTL
--     ts + INTERVAL 7 DAY TO VOLUME 'cold',
--     ts + INTERVAL 180 DAY DELETE;
-- ALTER TABLE demo.sg_ttl_tiered MATERIALIZE TTL;

ALTER TABLE demo.sg_ttl_tiered MATERIALIZE TTL;
OPTIMIZE TABLE demo.sg_ttl_tiered FINAL;

SELECT
    name,
    disk_name,
    rows,
    bytes_on_disk,
    move_ttl_info_min,
    move_ttl_info_max
FROM system.parts
WHERE database = 'demo'
  AND table = 'sg_ttl_tiered'
  AND active;

SELECT 'После настройки storage_policy в config.d смотрите disk_name=cold у старых parts' AS note;
