-- =============================================================================
-- 07_cow_mor_updates.sql — CoW (Copy-on-Write) vs MoR (Merge-on-Read), DELETE и MERGE
-- Зачем: выбор режима row-level updates, коррекция тарифов и refund через MERGE.
-- Домены: TransitPulse / MarketPulse / SensorGrid. Предусловие: 01–03 + 00_seed
-- Документация: docs/iceberg/row-level-updates.md
-- =============================================================================

-- MoR на TransitPulse trips (уже в 01_create_transitpulse.sql)
ALTER TABLE transitpulse.trips SET TBLPROPERTIES (
  'write.delete.mode' = 'merge-on-read',
  'write.update.mode' = 'merge-on-read',
  'write.merge.mode'  = 'merge-on-read'
);

-- CoW на редко меняемый каталог MarketPulse
ALTER TABLE marketpulse.product_catalog SET TBLPROPERTIES (
  'write.delete.mode' = 'copy-on-write',
  'write.update.mode' = 'copy-on-write',
  'write.merge.mode'  = 'copy-on-write'
);

-- MERGE: коррекция тарифа после спора (TransitPulse) — данные из 00_seed
MERGE INTO transitpulse.trips t
USING (
  SELECT trip_id,
         new_fare_cents AS fare_cents,
         'ADJUSTED' AS status,
         corrected_at AS updated_at
  FROM transitpulse.trip_corrections
  WHERE corrected_at >= TIMESTAMP '2026-11-28 00:00:00'
) c
ON t.trip_id = c.trip_id
WHEN MATCHED THEN UPDATE SET
  t.fare_cents = c.fare_cents,
  t.status     = c.status,
  t.updated_at = c.updated_at;

-- DELETE: бракованные точки SensorGrid (quality < 1 из seed)
DELETE FROM sensorgrid.telemetry
WHERE event_ts >= TIMESTAMP '2026-11-28 14:00:00'
  AND event_ts <  TIMESTAMP '2026-11-28 15:00:00'
  AND quality < 1;

-- MarketPulse refund через staging (таблица staging не в DDL — закомментировано)
-- MERGE INTO marketpulse.orders t
-- USING (
--   SELECT order_id, 'REFUNDED' AS status, refunded_cents, updated_at
--   FROM staging.order_refunds
-- ) s
-- ON t.order_id = s.order_id
-- WHEN MATCHED AND s.status = 'REFUNDED' THEN UPDATE SET
--   t.status = s.status,
--   t.refunded_cents = s.refunded_cents,
--   t.updated_at = s.updated_at;

-- Диагностика delete/update snapshots
SELECT snapshot_id, committed_at, operation
FROM transitpulse.trips.snapshots
ORDER BY committed_at DESC
LIMIT 5;
