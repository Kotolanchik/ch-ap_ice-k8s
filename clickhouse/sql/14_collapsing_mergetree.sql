-- 14 CollapsingMergeTree (TransitPulse — статусы поездки)
CREATE DATABASE IF NOT EXISTS demo;
DROP TABLE IF EXISTS demo.trip_status;

CREATE TABLE demo.trip_status
(
    trip_id UInt64,
    status LowCardinality(String),
    updated_at DateTime,
    Sign Int8
)
ENGINE = CollapsingMergeTree(Sign)
ORDER BY trip_id;

-- Создание
INSERT INTO demo.trip_status VALUES (1, 'started', now(), 1);
-- Смена статуса: cancel old + insert new
INSERT INTO demo.trip_status VALUES
    (1, 'started', now(), -1),
    (1, 'completed', now(), 1);

SELECT * FROM demo.trip_status ORDER BY updated_at;

SELECT trip_id, status, updated_at
FROM demo.trip_status FINAL
WHERE Sign = 1;

OPTIMIZE TABLE demo.trip_status FINAL;
SELECT * FROM demo.trip_status;
