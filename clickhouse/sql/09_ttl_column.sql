-- =============================================================================
-- 09_ttl_column.sql — column-level TTL (срок жизни отдельной колонки)
-- Зачем: обнулить тяжёлый geojson раньше, чем удалить всю строку поездки.
-- Домен: TransitPulse
-- =============================================================================


CREATE DATABASE IF NOT EXISTS demo;

DROP TABLE IF EXISTS demo.tp_trips_col_ttl;

CREATE TABLE demo.tp_trips_col_ttl
(
    trip_id UUID,
    city_id UInt16,
    started_at DateTime,
    fare Decimal(10, 2),
    route_geojson String TTL started_at + INTERVAL 14 DAY
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(started_at)
ORDER BY (city_id, started_at, trip_id)
TTL started_at + INTERVAL 365 DAY DELETE;

INSERT INTO demo.tp_trips_col_ttl VALUES
    (generateUUIDv4(), 1, now() - INTERVAL 2 DAY,  300.00, '{"type":"LineString","coords":[...fresh...]}'),
    (generateUUIDv4(), 1, now() - INTERVAL 20 DAY, 250.00, '{"type":"LineString","coords":[...old...]}'),
    (generateUUIDv4(), 2, now() - INTERVAL 40 DAY, 410.00, '{"type":"LineString","coords":[...older...]}');

SELECT 'before' AS stage, city_id, started_at, fare, length(route_geojson) AS geo_len
FROM demo.tp_trips_col_ttl
ORDER BY started_at;

ALTER TABLE demo.tp_trips_col_ttl MATERIALIZE TTL;
OPTIMIZE TABLE demo.tp_trips_col_ttl FINAL;

-- У старых строк route_geojson станет пустым default, fare сохранится
SELECT 'after_column_ttl' AS stage, city_id, started_at, fare, length(route_geojson) AS geo_len, route_geojson
FROM demo.tp_trips_col_ttl
ORDER BY started_at;
