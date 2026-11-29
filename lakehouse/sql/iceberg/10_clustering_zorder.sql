-- =============================================================================
-- 10_clustering_zorder.sql — sort order / clustering rewrite и Z-order (многомерная сортировка)
-- Зачем: WRITE ORDERED BY, sort-rewrite файлов, локальность GPS и кликов для фильтров.
-- Домены: SensorGrid / TransitPulse / MarketPulse
-- Документация: docs/iceberg/clustering-zorder.md
-- =============================================================================

-- Sort order на write (SensorGrid)
ALTER TABLE sensorgrid.telemetry
WRITE ORDERED BY event_ts, device_id;

ALTER TABLE sensorgrid.telemetry SET TBLPROPERTIES (
  'write.distribution-mode' = 'hash',
  'write.spark.fanout-enabled' = 'true'
);

-- Sort strategy rewrite (вчерашняя партиция)
CALL system.rewrite_data_files(
  table => 'sensorgrid.telemetry',
  strategy => 'sort',
  sort_order => 'event_ts, device_id',
  options => map(
    'target-file-size-bytes', '134217728',
    'rewrite-all', 'false'
  )
);

-- TransitPulse GPS: локальность трека
ALTER TABLE transitpulse.gps_points
WRITE ORDERED BY trip_id, event_ts;

CALL system.rewrite_data_files(
  table => 'transitpulse.gps_points',
  strategy => 'sort',
  sort_order => 'trip_id, event_ts',
  options => map('target-file-size-bytes', '134217728')
);

-- MarketPulse clicks — Z-order (имя strategy проверьте по версии Iceberg)
CALL system.rewrite_data_files(
  table => 'marketpulse.clicks',
  strategy => 'zorder',
  options => map(
    'target-file-size-bytes', '134217728',
    'zorder.columns', 'user_id,sku'
  )
);

-- До/после: узкие min/max в files (грубая оценка)
SELECT file_path, record_count, file_size_in_bytes
FROM marketpulse.clicks.files
LIMIT 10;