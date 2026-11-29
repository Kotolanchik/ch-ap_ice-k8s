-- =============================================================================
-- 01_create_transitpulse.sql — создание Iceberg-таблиц домена TransitPulse (городская мобильность)
-- Зачем: bronze/silver каркас озера для поездок и GPS; дальше эволюция схемы и time travel.
-- Движок: Spark SQL / Iceberg (Apache Iceberg — открытый табличный формат data lake)
-- Документация: docs/iceberg/spark-integration.md
-- =============================================================================

CREATE NAMESPACE IF NOT EXISTS transitpulse;

CREATE TABLE IF NOT EXISTS transitpulse.trips (
  trip_id        STRING,
  driver_id      STRING,
  rider_id       STRING,
  city_id        INT,
  trip_start_ts  TIMESTAMP,
  trip_end_ts    TIMESTAMP,
  fare_cents     BIGINT,
  currency       STRING,
  status         STRING,
  surge_multiplier DOUBLE,
  updated_at     TIMESTAMP
) USING iceberg
PARTITIONED BY (days(trip_start_ts), bucket(16, city_id))
TBLPROPERTIES (
  'format-version' = '2',
  'write.format.default' = 'parquet',
  'write.parquet.compression-codec' = 'zstd',
  'write.target-file-size-bytes' = '134217728',
  'write.delete.mode' = 'merge-on-read',
  'write.update.mode' = 'merge-on-read',
  'write.merge.mode' = 'merge-on-read'
);

CREATE TABLE IF NOT EXISTS transitpulse.gps_points (
  trip_id    STRING,
  event_ts   TIMESTAMP,
  lat        DOUBLE,
  lon        DOUBLE,
  speed_mps  DOUBLE,
  city_id    INT
) USING iceberg
PARTITIONED BY (days(event_ts), bucket(16, city_id))
TBLPROPERTIES (
  'format-version' = '2',
  'write.format.default' = 'parquet',
  'write.parquet.compression-codec' = 'zstd',
  'write.target-file-size-bytes' = '134217728'
);

CREATE TABLE IF NOT EXISTS transitpulse.trip_corrections (
  correction_id  STRING,
  trip_id        STRING,
  old_fare_cents BIGINT,
  new_fare_cents BIGINT,
  reason         STRING,
  operator_id    STRING,
  corrected_at   TIMESTAMP
) USING iceberg
PARTITIONED BY (days(corrected_at))
TBLPROPERTIES (
  'format-version' = '2',
  'write.format.default' = 'parquet'
);
