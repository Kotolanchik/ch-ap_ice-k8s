-- =============================================================================
-- 12_acid_concurrency_notes.sql — ACID и optimistic concurrency (оптимистичный контроль версий)
-- Зачем: сериализация коммитов, partition overwrite, read-your-writes на фиксированном snapshot.
-- Домены: TransitPulse / MarketPulse. Предусловие: 01 + 00_seed
-- Документация: docs/iceberg/acid-transactions.md, docs/iceberg/concurrency-and-isolation.md
-- =============================================================================

-- История коммитов: видно чередование append / merge
SELECT made_current_at, snapshot_id, parent_id
FROM transitpulse.trips.history
ORDER BY made_current_at DESC
LIMIT 15;

-- Два append из разных job обычно сериализуются в два snapshot подряд
-- (симуляция — два INSERT в одной сессии; полная схема из 01)
-- После 04 schema evolution у trips есть payment_method — указываем NULL явно
INSERT INTO transitpulse.trips VALUES
  ('tp-race-a', 'drv-9', 'rid-9', 1,
   TIMESTAMP '2026-11-29 11:00:00', TIMESTAMP '2026-11-29 11:20:00',
   100, 'USD', 'COMPLETED', 1.0, TIMESTAMP '2026-11-29 11:20:00', NULL);

INSERT INTO transitpulse.trips VALUES
  ('tp-race-b', 'drv-9', 'rid-8', 2,
   TIMESTAMP '2026-11-29 11:05:00', TIMESTAMP '2026-11-29 11:25:00',
   200, 'USD', 'COMPLETED', 1.0, TIMESTAMP '2026-11-29 11:25:00', NULL);

-- Partition-scoped overwrite снижает конфликт metadata
-- (staging.gps_points нет в DDL — используем overwrite из самой таблицы как no-op demo)
INSERT OVERWRITE transitpulse.gps_points
SELECT trip_id, event_ts, lat, lon, speed_mps, city_id
FROM transitpulse.gps_points
WHERE event_ts >= TIMESTAMP '2026-11-28 00:00:00'
  AND event_ts <  TIMESTAMP '2026-11-30 00:00:00';

-- Read-your-writes: текущий count после append
SELECT count(*) AS cnt_now FROM transitpulse.trips;

-- As-of по самому свежему snapshot (VERSION AS OF <id> — подставьте из .snapshots)
-- SELECT count(*) AS cnt_versioned
-- FROM transitpulse.trips VERSION AS OF 8394572918457293845;

-- MarketPulse: избегайте full-table overwrite при параллельном CDC
-- Предпочитайте MERGE с staging по order_id (см. 07_cow_mor_updates.sql)

-- SensorGrid: compaction только на закрытых днях
-- WHERE days(event_ts) < current_date - interval '1' day в rewrite_data_files
