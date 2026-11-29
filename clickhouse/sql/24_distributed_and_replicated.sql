-- =============================================================================
-- 24_distributed_and_replicated.sql — Distributed + ReplicatedMergeTree (кластер)
-- Зачем: шардирование запросов и отказоустойчивость; на single-node — локальная модель.
-- Домен: TransitPulse
-- Профиль: docker compose --profile ha (2 узла + Keeper + macros)
-- Кластер: polylake (1 shard × 2 replicas) — см. remote_servers.xml
-- Multi-shard + quorum: см. 29_multishard_and_quorum.sql
-- =============================================================================

CREATE DATABASE IF NOT EXISTS polylake;

-- ===== Single-node / обе ноды: локальная таблица как источник =====
DROP TABLE IF EXISTS polylake.tp_trips_local;

CREATE TABLE polylake.tp_trips_local
(
    trip_id UUID,
    city_id UInt16,
    started_at DateTime,
    fare Decimal(10, 2)
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(started_at)
ORDER BY (city_id, started_at, trip_id);

INSERT INTO polylake.tp_trips_local VALUES
    (generateUUIDv4(), 1, '2026-09-01 08:00:00', 120.00),
    (generateUUIDv4(), 2, '2026-09-01 09:00:00', 95.50);

SELECT 'local_only' AS mode, city_id, count(), sum(fare)
FROM polylake.tp_trips_local
GROUP BY city_id;

-- ===== CLUSTER (HA) — ReplicatedMergeTree + Distributed ON CLUSTER polylake =====
-- Требует: --profile ha, Keeper, macros {shard}/{replica}, remote_servers polylake.
-- Идемпотентно: DROP IF EXISTS ON CLUSTER, затем CREATE.

DROP TABLE IF EXISTS polylake.tp_trips_dist ON CLUSTER polylake;
DROP TABLE IF EXISTS polylake.tp_trips_rmt ON CLUSTER polylake;

CREATE TABLE polylake.tp_trips_rmt ON CLUSTER polylake
(
    trip_id UUID,
    city_id UInt16,
    started_at DateTime,
    fare Decimal(10, 2)
)
ENGINE = ReplicatedMergeTree('/clickhouse/tables/{shard}/polylake/tp_trips_rmt', '{replica}')
PARTITION BY toYYYYMM(started_at)
ORDER BY (city_id, started_at, trip_id);

CREATE TABLE polylake.tp_trips_dist ON CLUSTER polylake
AS polylake.tp_trips_rmt
ENGINE = Distributed('polylake', 'polylake', 'tp_trips_rmt', cityHash64(trip_id));

INSERT INTO polylake.tp_trips_dist
SELECT * FROM polylake.tp_trips_local;

-- Дать репликации секунду (на smoke достаточно; в CI — retry)
SELECT 'rmt_after_insert' AS mode, count() AS cnt, sum(fare) AS fare_sum
FROM polylake.tp_trips_rmt;

SELECT 'dist_after_insert' AS mode, count() AS cnt, sum(fare) AS fare_sum
FROM polylake.tp_trips_dist;

SELECT
    database,
    table,
    is_readonly,
    absolute_delay,
    total_replicas,
    active_replicas
FROM system.replicas
WHERE database = 'polylake' AND table = 'tp_trips_rmt';
