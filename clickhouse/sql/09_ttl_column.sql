-- 09 Column-level TTL (PII / тяжёлые поля очищаются раньше строк)
CREATE DATABASE IF NOT EXISTS demo;
DROP TABLE IF EXISTS demo.trips_column_ttl;

CREATE TABLE demo.trips_column_ttl
(
    trip_id UInt64,
    started_at DateTime,
    fare Decimal(10, 2),
    passenger_phone String TTL started_at + INTERVAL 30 DAY,
    raw_gps String TTL started_at + INTERVAL 7 DAY
)
ENGINE = MergeTree
ORDER BY (started_at, trip_id)
TTL started_at + INTERVAL 180 DAY DELETE;

INSERT INTO demo.trips_column_ttl VALUES
    (1, now() - INTERVAL 40 DAY, 120, '+79001112233', 'latlon...'),
    (2, now() - INTERVAL 3 DAY, 80, '+79005556677', 'latlon...');

ALTER TABLE demo.trips_column_ttl MATERIALIZE TTL;
OPTIMIZE TABLE demo.trips_column_ttl FINAL;

-- phone/raw_gps для старой поездки должны стать пустыми (default)
SELECT trip_id, started_at, fare, passenger_phone, raw_gps
FROM demo.trips_column_ttl
ORDER BY trip_id;
