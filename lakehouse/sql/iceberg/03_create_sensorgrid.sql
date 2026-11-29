CREATE TABLE IF NOT EXISTS sensorgrid.telemetry (
    device_id STRING,
    site_id STRING,
    ts TIMESTAMP,
    temperature DOUBLE,
    humidity DOUBLE,
    battery_pct INT,
    firmware STRING,
    metric_keys ARRAY<STRING>,
    metric_values ARRAY<DOUBLE>
)
USING iceberg
PARTITIONED BY (days(ts), site_id);
