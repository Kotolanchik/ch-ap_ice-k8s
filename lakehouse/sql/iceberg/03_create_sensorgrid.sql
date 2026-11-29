-- =============================================================================
-- 03_create_sensorgrid.sql — создание Iceberg-таблиц домена SensorGrid (IoT-телеметрия)
-- Зачем: telemetry / registry / alerts — каркас под мелкие файлы и дальнейший maintenance.
-- Движок: Spark SQL / Iceberg (табличный формат data lake)
-- Документация: docs/iceberg/partition-evolution.md, docs/iceberg/compaction-and-maintenance.md
-- =============================================================================

CREATE NAMESPACE IF NOT EXISTS sensorgrid;

-- Пилотный spec часто hours(event_ts); здесь сразу days + bucket как «steady state».
-- Эволюцию hours → days см. комментарии внизу и docs/iceberg/partition-evolution.md.

CREATE TABLE IF NOT EXISTS sensorgrid.telemetry (
  device_id  STRING,
  region     STRING,
  event_ts   TIMESTAMP,
  metric     STRING,
  value      DOUBLE,
  quality    INT,
  firmware_version STRING
) USING iceberg
PARTITIONED BY (days(event_ts), bucket(8, device_id))
TBLPROPERTIES (
  'format-version' = '2',
  'write.format.default' = 'parquet',
  'write.parquet.compression-codec' = 'zstd',
  'write.target-file-size-bytes' = '134217728'
);

CREATE TABLE IF NOT EXISTS sensorgrid.device_registry (
  device_id    STRING,
  region       STRING,
  device_type  STRING,
  installed_at TIMESTAMP,
  is_active    BOOLEAN
) USING iceberg
PARTITIONED BY (bucket(16, device_id))
TBLPROPERTIES (
  'format-version' = '2',
  'write.format.default' = 'parquet'
);

CREATE TABLE IF NOT EXISTS sensorgrid.alerts (
  alert_id   STRING,
  device_id  STRING,
  metric     STRING,
  severity   STRING,
  message    STRING,
  raised_at  TIMESTAMP
) USING iceberg
PARTITIONED BY (days(raised_at))
TBLPROPERTIES (
  'format-version' = '2',
  'write.format.default' = 'parquet'
);

CREATE TABLE IF NOT EXISTS sensorgrid.calibration_events (
  calibration_id STRING,
  device_id      STRING,
  calibrated_at  TIMESTAMP,
  offset_value   DOUBLE,
  operator       STRING
) USING iceberg
PARTITIONED BY (days(calibrated_at))
TBLPROPERTIES (
  'format-version' = '2',
  'write.format.default' = 'parquet'
);

-- Пример partition evolution (выполнять отдельно на существующей таблице с hours):
-- ALTER TABLE sensorgrid.telemetry
--   SET PARTITION SPEC (days(event_ts), bucket(8, device_id));
