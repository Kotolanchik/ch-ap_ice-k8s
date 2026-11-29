-- PolyLake / TransitPulse — демо time travel / snapshots
-- Docs: docs/iceberg/time-travel.md

-- История снимков
SELECT snapshot_id, committed_at, operation, summary
FROM transitpulse.trips.snapshots
ORDER BY committed_at DESC;

SELECT * FROM transitpulse.trips.history;

-- Текущее состояние поездки
SELECT trip_id, fare_cents, status, updated_at
FROM transitpulse.trips
WHERE trip_id = 'tp-demo-001';

-- As-of по timestamp (подставьте момент ДО коррекции тарифа)
SELECT trip_id, fare_cents, status, updated_at
FROM transitpulse.trips
TIMESTAMP AS OF '2026-11-20 12:00:00'
WHERE trip_id = 'tp-demo-001';

-- As-of по snapshot_id (подставьте id из .snapshots)
-- SELECT * FROM transitpulse.trips VERSION AS OF 8394572918457293845
-- WHERE trip_id = 'tp-demo-001';

-- Пример отката всей таблицы (ОСТОРОЖНО на shared env)
-- CALL system.rollback_to_snapshot('transitpulse.trips', 8394572918457293845);

-- Audit join: current vs as-of
-- SELECT c.trip_id, c.fare_cents AS fare_now, p.fare_cents AS fare_then
-- FROM transitpulse.trips c
-- JOIN (
--   SELECT trip_id, fare_cents
--   FROM transitpulse.trips TIMESTAMP AS OF '2026-11-20 12:00:00'
-- ) p ON c.trip_id = p.trip_id
-- WHERE c.fare_cents <> p.fare_cents;

-- Тег на финансовый/регуляторный срез (синтаксис зависит от версии)
-- ALTER TABLE transitpulse.trips CREATE TAG `regulator_slice_2026_q3`;
