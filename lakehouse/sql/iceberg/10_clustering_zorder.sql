-- =============================================================================
-- 10_clustering_zorder.sql — sort order / clustering rewrite (и заметка про Z-order)
-- Зачем: WRITE ORDERED BY, sort-rewrite файлов, локальность GPS и кликов для фильтров.
-- Домены: SensorGrid / TransitPulse / MarketPulse. Предусловие: 01–03 + 00_seed
-- Документация: docs/iceberg/clustering-zorder.md
-- =============================================================================

-- Sort order на write (SensorGrid)
ALTER TABLE sensorgrid.telemetry
WRITE ORDERED BY event_ts, device_id;

ALTER TABLE sensorgrid.telemetry SET TBLPROPERTIES (
  'write.distribution-mode' = 'hash',
  'write.spark.fanout-enabled' = 'true'
);

-- Sort strategy rewrite
CALL system.rewrite_data_files(
  table => 'sensorgrid.telemetry',
  strategy => 'sort',
  sort_order => 'event_ts, device_id',
  options => map(
    'target-file-size-bytes', '134217728',
    'rewrite-all', 'true'
  )
);

-- TransitPulse GPS: локальность трека
ALTER TABLE transitpulse.gps_points
WRITE ORDERED BY trip_id, event_ts;

CALL system.rewrite_data_files(
  table => 'transitpulse.gps_points',
  strategy => 'sort',
  sort_order => 'trip_id, event_ts',
  options => map('target-file-size-bytes', '134217728', 'rewrite-all', 'true')
);

-- Z-order: зависит от версии Iceberg; на 1.6 часто через sort + multi-column.
-- Явный strategy => 'zorder' закомментирован — не везде доступен как CALL.
-- CALL system.rewrite_data_files(
--   table => 'marketpulse.clicks',
--   strategy => 'zorder',
--   options => map(
--     'target-file-size-bytes', '134217728',
--     'zorder.columns', 'user_id,product_id'
--   )
-- );

-- Sort rewrite для clicks (колонки из 02: user_id, product_id)
CALL system.rewrite_data_files(
  table => 'marketpulse.clicks',
  strategy => 'sort',
  sort_order => 'user_id, product_id',
  options => map('target-file-size-bytes', '134217728', 'rewrite-all', 'true')
);

SELECT file_path, record_count, file_size_in_bytes
FROM marketpulse.clicks.files
LIMIT 10;
