-- =============================================================================
-- 09_maintenance.sql — maintenance (обслуживание: компактация, expire, orphans)
-- Зачем: rewrite_data_files (binpack), expire_snapshots, remove_orphan_files после MoR.
-- Домены: SensorGrid (короткий retention) / TransitPulse (длинный аудит)
-- Документация: docs/iceberg/compaction-and-maintenance.md
-- =============================================================================

-- 1) Binpack — SensorGrid telemetry (IoT мелкие файлы)
CALL system.rewrite_data_files(
  table => 'sensorgrid.telemetry',
  strategy => 'binpack',
  options => map(
    'target-file-size-bytes', '134217728',
    'min-input-files', '5',
    'max-concurrent-file-group-rewrites', '4'
  )
);

-- 2) Expire snapshots — короче история для raw telemetry
CALL system.expire_snapshots(
  table => 'sensorgrid.telemetry',
  retain_last => 20
);

-- 3) TransitPulse trips — длиннее retention для аудита/регулятора
CALL system.expire_snapshots(
  table => 'transitpulse.trips',
  older_than => TIMESTAMP '2025-01-01 00:00:00',
  retain_last => 100
);

-- 4) Удалить delete files после MoR compaction (apply deletes)
-- CALL system.rewrite_position_delete_files(table => 'transitpulse.trips');

-- 5) Orphan cleanup — только с безопасным older_than в проде
-- CALL system.remove_orphan_files(
--   table => 'sensorgrid.telemetry',
--   older_than => TIMESTAMP '2026-11-01 00:00:00'
-- );

-- 6) MarketPulse clicks — rewrite по партиции дня
-- CALL system.rewrite_data_files(
--   table => 'marketpulse.clicks',
--   strategy => 'binpack',
--   where => 'days(click_ts) = 20456'
-- );

SELECT file_path, file_size_in_bytes
FROM sensorgrid.telemetry.files
ORDER BY file_size_in_bytes ASC
LIMIT 20;