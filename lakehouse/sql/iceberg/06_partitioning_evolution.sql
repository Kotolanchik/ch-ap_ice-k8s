-- =============================================================================
-- 06_partitioning_evolution.sql — partition evolution (смена спеки партиционирования)
-- Зачем: hidden partitioning, ADD/REPLACE PARTITION FIELD (Spark SQL; не SET PARTITION SPEC).
-- Домены: SensorGrid / MarketPulse / TransitPulse. Предусловие: 03 + 00_seed
-- Документация: docs/iceberg/partition-evolution.md
-- =============================================================================

-- Hidden: фильтр по event_ts, без колонки partition в SELECT
SELECT device_id, avg(value) AS avg_val
FROM sensorgrid.telemetry
WHERE event_ts >= TIMESTAMP '2026-11-28 00:00:00'
  AND event_ts <  TIMESTAMP '2026-11-30 00:00:00'
  AND metric = 'temperature'
GROUP BY device_id;

-- Текущая partition spec (Spark)
DESCRIBE EXTENDED sensorgrid.telemetry;

-- Spark SQL partition evolution: ADD / DROP / REPLACE PARTITION FIELD
-- (синтаксис SET PARTITION SPEC — Flink/API; в Spark 3.5 + Iceberg 1.6 не парсится)

-- MarketPulse clicks: добавить bucket по product_id (было только days(ts))
ALTER TABLE marketpulse.clicks
  ADD PARTITION FIELD bucket(32, product_id);

-- SensorGrid: пример REPLACE (days уже есть — no-op-like demo через REPLACE тем же transform)
-- ALTER TABLE sensorgrid.telemetry
--   REPLACE PARTITION FIELD event_ts_day WITH days(event_ts);

-- TransitPulse: пример ADD identity (закомментирован — нужна колонка region)
-- ALTER TABLE transitpulse.trips ADD PARTITION FIELD bucket(32, driver_id);

SELECT partition, file_count, total_data_file_size_in_bytes
FROM sensorgrid.telemetry.partitions
ORDER BY partition;
