-- =============================================================================
-- 24_distributed_and_replicated.sql — Distributed + ReplicatedMergeTree (кластер / реплики)
-- Зачем: шардирование запросов и отказоустойчивость; на single-node — локальная модель.
-- Домен: TransitPulse
-- =============================================================================


CREATE DATABASE IF NOT EXISTS polylake;

-- ===== Single-node: локальная таблица как источник для Distributed-логики =====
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

-- Distributed-пример (кластер polylake из remote_servers.xml):
-- DROP TABLE IF EXISTS polylake.tp_trips_dist;
-- CREATE TABLE polylake.tp_trips_dist AS polylake.tp_trips_local
-- ENGINE = Distributed('polylake', 'polylake', 'tp_trips_local', cityHash64(trip_id));

SELECT 'local_only' AS mode, city_id, count(), sum(fare)
FROM polylake.tp_trips_local
GROUP BY city_id;

-- ===== CLUSTER ONLY — при --profile ha (2 узла + macros + keeper) =====
-- Имя кластера: polylake (см. clickhouse/docker/config.d/remote_servers.xml)
/*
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
*/