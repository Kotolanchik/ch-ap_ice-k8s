-- =============================================================================
-- 05_time_travel_demo.sql — time travel (чтение данных на момент в прошлом) по snapshot
-- Зачем: as-of по timestamp/snapshot_id, history, rollback и теги для аудита тарифов.
-- Домен: TransitPulse (поездки). Движок: Spark SQL / Iceberg
-- Предусловие: 01 + 00_seed (есть snapshots). Документация: docs/iceberg/time-travel.md
-- =============================================================================

-- История снимков
SELECT snapshot_id, committed_at, operation
FROM transitpulse.trips.snapshots
ORDER BY committed_at DESC;

SELECT * FROM transitpulse.trips.history;

-- Текущее состояние поездки
SELECT trip_id, fare_cents, status, updated_at
FROM transitpulse.trips
WHERE trip_id = 'tp-demo-001';

-- As-of по timestamp (после seed; на пустой таблице будет 0 строк — это ок)
SELECT trip_id, fare_cents, status, updated_at
FROM transitpulse.trips
TIMESTAMP AS OF '2026-11-29 23:59:59'
WHERE trip_id = 'tp-demo-001';

-- As-of по snapshot_id (подставьте id из .snapshots при необходимости)
-- SELECT * FROM transitpulse.trips VERSION AS OF 8394572918457293845
-- WHERE trip_id = 'tp-demo-001';

-- Откат всей таблицы (ОСТОРОЖНО — закомментирован для e2e)
-- CALL system.rollback_to_snapshot('transitpulse.trips', 8394572918457293845);

-- Тег на финансовый/регуляторный срез (синтаксис зависит от версии; опционально)
-- ALTER TABLE transitpulse.trips CREATE TAG `regulator_slice_2026_q3`;
