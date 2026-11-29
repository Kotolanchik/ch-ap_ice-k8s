-- =============================================================================
-- 11_metadata_tables.sql — metadata tables (системные таблицы Iceberg: snapshots, files, …)
-- Зачем: обзор snapshots/history/files/manifests/partitions — диагностика и skew.
-- Домены: TransitPulse / MarketPulse / SensorGrid
-- Документация: docs/iceberg/metadata-tables.md
-- =============================================================================

-- Snapshots (все домены — шаблон)
SELECT 'transitpulse.trips' AS tbl, snapshot_id, committed_at, operation, summary
FROM transitpulse.trips.snapshots
ORDER BY committed_at DESC
LIMIT 5;

SELECT 'marketpulse.orders' AS tbl, snapshot_id, committed_at, operation
FROM marketpulse.orders.snapshots
ORDER BY committed_at DESC
LIMIT 5;

SELECT 'sensorgrid.telemetry' AS tbl, snapshot_id, committed_at, operation
FROM sensorgrid.telemetry.snapshots
ORDER BY committed_at DESC
LIMIT 5;

-- History
SELECT *
FROM transitpulse.trips.history
ORDER BY made_current_at DESC
LIMIT 10;

-- Files: размер и партиция
SELECT file_path, file_format, file_size_in_bytes, record_count, partition
FROM sensorgrid.telemetry.files
ORDER BY file_size_in_bytes DESC
LIMIT 25;

-- Manifests (Iceberg 1.6: partition_summaries, не partition_summary)
SELECT path, length, partition_summaries, added_snapshot_id
FROM sensorgrid.telemetry.manifests
LIMIT 20;

-- Partitions: skew
SELECT partition,
       file_count,
       total_data_file_size_in_bytes,
       record_count
FROM marketpulse.clicks.partitions
ORDER BY total_data_file_size_in_bytes DESC
LIMIT 20;

-- Refs (branches/tags)
SELECT *
FROM transitpulse.trips.refs;