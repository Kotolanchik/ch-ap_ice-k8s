-- =============================================================================
-- 12_acid_concurrency_notes.sql — ACID и optimistic concurrency (оптимистичный контроль версий)
-- Зачем: сериализация коммитов, partition overwrite, read-your-writes на фиксированном snapshot.
-- Домены: TransitPulse / MarketPulse. Учебные запросы, не прод-скрипт.
-- Документация: docs/iceberg/acid-transactions.md, docs/iceberg/concurrency-and-isolation.md
-- =============================================================================

-- Базовый snapshot до конкурентных writers
SELECT snapshot_id, committed_at, summary
FROM transitpulse.trips
FOR SYSTEM_TIME AS OF CURRENT_TIMESTAMP;

-- История коммитов: видно чередование append / merge
SELECT made_current_at, snapshot_id, parent_id
FROM transitpulse.trips.history
ORDER BY made_current_at DESC
LIMIT 15;

-- Два append из разных job обычно сериализуются в два snapshot подряд
-- (симуляция — два INSERT в одной сессии)
INSERT INTO transitpulse.trips VALUES
  ('tp-race-a', 1, TIMESTAMP '2026-11-29 11:00:00', 100, 'COMPLETED');

INSERT INTO transitpulse.trips VALUES
  ('tp-race-b', 2, TIMESTAMP '2026-11-29 11:05:00', 200, 'COMPLETED');

-- Partition-scoped overwrite снижает конфликт metadata
INSERT OVERWRITE transitpulse.gps_points
SELECT trip_id, event_ts, lat, lon, speed_mps, city_id
FROM staging.gps_points
WHERE event_ts >= TIMESTAMP '2026-11-28 00:00:00'
  AND event_ts <  TIMESTAMP '2026-11-29 00:00:00';

-- Read-your-writes: читатель на фиксированном snapshot
SELECT count(*) AS cnt_versioned
FROM transitpulse.trips VERSION AS OF (
  SELECT snapshot_id
  FROM transitpulse.trips.snapshots
  ORDER BY committed_at DESC
  OFFSET 2 LIMIT 1
);

-- MarketPulse: избегайте full-table overwrite при параллельном CDC
-- Предпочитайте MERGE с staging по order_id (см. 07_cow_mor_updates.sql)

-- SensorGrid: compaction только на закрытых днях (комментарий для ops)
-- WHERE days(event_ts) < current_date - interval '1' day в rewrite_data_files