-- =============================================================================
-- 08_ttl_recompress.sql — TTL RECOMPRESS (пересжатие codec со временем)
-- Зачем: после hot-периода сжать сильнее (ZSTD), экономия без немедленного DELETE.
-- Домен: TransitPulse (треки) / SensorGrid
-- =============================================================================


CREATE DATABASE IF NOT EXISTS demo;

DROP TABLE IF EXISTS demo.tp_ttl_recompress;

CREATE TABLE demo.tp_ttl_recompress
(
    trip_id UUID,
    ts DateTime,
    track_blob String CODEC(LZ4)
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (ts, trip_id)
TTL
    ts + INTERVAL 3 DAY RECOMPRESS CODEC(ZSTD(9)),
    ts + INTERVAL 90 DAY DELETE;

INSERT INTO demo.tp_ttl_recompress
SELECT
    generateUUIDv4(),
    now() - INTERVAL number DAY,
    repeat('gps-point;', 100)
FROM numbers(15);

SELECT
    count() AS parts,
    sum(rows) AS rows,
    min(min_time) AS min_ts,
    max(max_time) AS max_ts,
    formatReadableSize(sum(bytes_on_disk)) AS on_disk
FROM system.parts
WHERE database = 'demo' AND table = 'tp_ttl_recompress' AND active;

ALTER TABLE demo.tp_ttl_recompress MATERIALIZE TTL;
OPTIMIZE TABLE demo.tp_ttl_recompress FINAL;

-- После recompress размер parts может измениться (ZSTD vs LZ4)
SELECT
    name,
    rows,
    data_compressed_bytes,
    data_uncompressed_bytes,
    round(data_uncompressed_bytes / greatest(data_compressed_bytes, 1), 2) AS ratio
FROM system.parts
WHERE database = 'demo'
  AND table = 'tp_ttl_recompress'
  AND active
ORDER BY name;

SELECT trip_id, ts, length(track_blob) AS blob_len
FROM demo.tp_ttl_recompress
ORDER BY ts
LIMIT 5;
