-- =============================================================================
-- 29_multishard_and_quorum.sql — multi-shard Distributed + insert quorum (HA)
-- Зачем: доказать 2 шарда (polylake_ms) и quorum insert на HA-кластере polylake.
-- Предусловие: docker compose --profile ha (ch-01 + ch-02 + Keeper).
-- Конфиг: clickhouse/docker/config.d/remote_servers.xml
-- Домен: TransitPulse
--
-- Модель лаборатории (2 узла):
--   polylake    = 1 shard × 2 replicas  → quorum / failover
--   polylake_ms = 2 shards × 1 replica → шардирование по ключу
-- Multi-shard здесь на MergeTree (не RMT): разные {shard} macros на 2 нодах
-- сломали бы HA-демо RMT. Для прод-RMT multi-shard нужны ≥4 узла или
-- отдельные macros-профили (документировано в clickhouse/docker/README.md).
-- =============================================================================

CREATE DATABASE IF NOT EXISTS polylake;

-- ---------- A) Multi-shard: локальные таблицы + Distributed(polylake_ms) ----------
-- Создаём local на ОБОИХ узлах через ON CLUSTER (имя таблицы одно, данные разные).

DROP TABLE IF EXISTS polylake.tp_ms_dist ON CLUSTER polylake;
DROP TABLE IF EXISTS polylake.tp_ms_local ON CLUSTER polylake;

CREATE TABLE polylake.tp_ms_local ON CLUSTER polylake
(
    trip_id UUID,
    city_id UInt16,
    started_at DateTime,
    fare Decimal(10, 2)
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(started_at)
ORDER BY (city_id, started_at, trip_id);

-- Distributed смотрит в кластер polylake_ms (2 шарда: ch-01 и ch-02)
CREATE TABLE polylake.tp_ms_dist ON CLUSTER polylake
AS polylake.tp_ms_local
ENGINE = Distributed('polylake_ms', 'polylake', 'tp_ms_local', city_id);

-- Вставка через Distributed: city_id=1 → shard1 (ch-01), city_id=2 → shard2 (ch-02)
INSERT INTO polylake.tp_ms_dist VALUES
    (generateUUIDv4(), 1, '2026-09-10 08:00:00', 100.00),
    (generateUUIDv4(), 1, '2026-09-10 08:05:00', 110.00),
    (generateUUIDv4(), 2, '2026-09-10 09:00:00', 200.00),
    (generateUUIDv4(), 2, '2026-09-10 09:10:00', 210.00);

-- Агрегат со всех шардов
SELECT 'ms_dist_all' AS mode, city_id, count() AS cnt, sum(fare) AS fare_sum
FROM polylake.tp_ms_dist
GROUP BY city_id
ORDER BY city_id;

-- Локальный срез на ЭТОЙ ноде (запускайте на ch-01 и ch-02 — разные city_id)
SELECT 'ms_local_this_node' AS mode, hostName() AS host, city_id, count() AS cnt
FROM polylake.tp_ms_local
GROUP BY city_id
ORDER BY city_id;

-- Топология кластеров
SELECT cluster, shard_num, replica_num, host_name
FROM system.clusters
WHERE cluster IN ('polylake', 'polylake_ms')
ORDER BY cluster, shard_num, replica_num;

-- ---------- B) Quorum insert на HA ReplicatedMergeTree (polylake) ----------
DROP TABLE IF EXISTS polylake.tp_quorum_rmt ON CLUSTER polylake;

CREATE TABLE polylake.tp_quorum_rmt ON CLUSTER polylake
(
    event_id UUID,
    city_id UInt16,
    ts DateTime,
    payload String
)
ENGINE = ReplicatedMergeTree('/clickhouse/tables/{shard}/polylake/tp_quorum_rmt', '{replica}')
PARTITION BY toYYYYMM(ts)
ORDER BY (city_id, ts, event_id);

-- insert_quorum = N: INSERT ждёт подтверждения от N реплик (здесь 2 = обе ноды).
-- insert_quorum_parallel_mode / insert_quorum_timeout_ms — тонкая настройка.
SET insert_quorum = 2;
SET insert_quorum_timeout = 5000;

INSERT INTO polylake.tp_quorum_rmt VALUES
    (generateUUIDv4(), 1, now(), 'quorum-ok-1'),
    (generateUUIDv4(), 2, now(), 'quorum-ok-2');

SELECT 'quorum_rmt' AS mode, count() AS cnt FROM polylake.tp_quorum_rmt;

SELECT
    table,
    total_replicas,
    active_replicas,
    absolute_delay,
    queue_size
FROM system.replicas
WHERE database = 'polylake' AND table = 'tp_quorum_rmt';
