-- =============================================================================
-- 06_partitioning_evolution.sql — partition evolution (смена спеки партиционирования)
-- Зачем: hidden partitioning, SET PARTITION SPEC (hours→days), рост bucket без rewrite всех файлов.
-- Домены: SensorGrid / MarketPulse / TransitPulse. Предусловие: 03_create_sensorgrid.sql
-- Документация: docs/iceberg/partition-evolution.md
-- =============================================================================

-- Hidden: фильтр по event_ts, без колонки partition в SELECT
SELECT device_id, avg(value) AS avg_val
FROM sensorgrid.telemetry
WHERE event_ts >= TIMESTAMP '2026-11-28 00:00:00'
  AND event_ts <  TIMESTAMP '2026-11-29 00:00:00'
  AND metric = 'temperature'
GROUP BY device_id;

-- Текущая partition spec (Spark)
DESCRIBE EXTENDED sensorgrid.telemetry;

-- Эволюция: с hours → days (новые writes под новым spec_id; старые файлы валидны)
ALTER TABLE sensorgrid.telemetry
  SET PARTITION SPEC (
    days(event_ts),
    bucket(8, device_id)
  );

-- MarketPulse: увеличить bucket для роста SKU
ALTER TABLE marketpulse.clicks
  SET PARTITION SPEC (
    days(click_ts),
    bucket(32, sku)
  );

-- TransitPulse: добавить identity по region при мульти-городе (пример)
-- ALTER TABLE transitpulse.trips
--   SET PARTITION SPEC (
--     days(trip_start_ts),
--     identity(region),
--     bucket(16, city_id)
--   );

-- Опционально: rewrite старых hourly-файлов под daily layout (долго; CronJob)
-- CALL system.rewrite_data_files(
--   table => 'sensorgrid.telemetry',
--   strategy => 'binpack',
--   where => 'days(event_ts) = 20456'
-- );

SELECT partition, file_count, total_data_file_size_in_bytes
FROM sensorgrid.telemetry.partitions
ORDER BY partition;