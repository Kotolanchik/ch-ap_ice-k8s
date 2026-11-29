-- =============================================================================
-- 26_partitions_attach_detach.sql — партиции, ATTACH / DETACH / DROP PARTITION
-- Домен: TransitPulse (архив месяцев поездок)
-- Документация: docs/clickhouse/partitioning-and-keys.md, architecture.md
-- =============================================================================

CREATE DATABASE IF NOT EXISTS polylake;

DROP TABLE IF EXISTS polylake.tp_trips_parts;

CREATE TABLE polylake.tp_trips_parts
(
    trip_id UUID,
    city_id UInt16,
    started_at DateTime,
    fare Decimal(10, 2)
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(started_at)
ORDER BY (city_id, started_at, trip_id);

INSERT INTO polylake.tp_trips_parts VALUES
    (generateUUIDv4(), 1, '2026-01-10 08:00:00', 100),
    (generateUUIDv4(), 1, '2026-02-10 08:00:00', 110);

SELECT partition, count() AS parts, sum(rows) AS rows
FROM system.parts
WHERE database = 'polylake' AND table = 'tp_trips_parts' AND active
GROUP BY partition
ORDER BY partition;

-- Перенос партиции «в сайд» (детач) — данные не в активных parts, файлы остаются
ALTER TABLE polylake.tp_trips_parts DETACH PARTITION '202601';

SELECT
    partition,
    active,
    count() AS parts,
    sum(rows) AS rows
FROM system.parts
WHERE database = 'polylake' AND table = 'tp_trips_parts'
GROUP BY partition, active
ORDER BY partition, active;

-- Возврат партиции без перезаливки
ALTER TABLE polylake.tp_trips_parts ATTACH PARTITION '202601';

SELECT count() AS total_rows FROM polylake.tp_trips_parts;

-- Быстрое удаление целого месяца (на проде — после бэкапа)
-- ALTER TABLE polylake.tp_trips_parts DROP PARTITION '202602';

SELECT partition, sum(rows) AS rows
FROM system.parts
WHERE database = 'polylake' AND table = 'tp_trips_parts' AND active
GROUP BY partition
ORDER BY partition;