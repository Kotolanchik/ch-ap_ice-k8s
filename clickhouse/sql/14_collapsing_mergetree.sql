-- =============================================================================
-- 14_collapsing_mergetree.sql — CollapsingMergeTree (Sign: +1/−1 сворачивание версий)
-- Зачем: менять состояние сущности (статус поездки) вставками, без UPDATE.
-- Домен: TransitPulse
-- =============================================================================


CREATE DATABASE IF NOT EXISTS demo;

DROP TABLE IF EXISTS demo.tp_trip_state;

CREATE TABLE demo.tp_trip_state
(
    trip_id UUID,
    status LowCardinality(String),
    driver_id UInt64,
    updated_at DateTime,
    Sign Int8
)
ENGINE = CollapsingMergeTree(Sign)
ORDER BY trip_id;

-- Создали поездку
INSERT INTO demo.tp_trip_state VALUES
    ('11111111-1111-1111-1111-111111111111', 'created', 0,    '2026-06-01 10:00:00',  1);

-- Обновление статуса: отмена старой версии + новая
INSERT INTO demo.tp_trip_state VALUES
    ('11111111-1111-1111-1111-111111111111', 'created',  0,    '2026-06-01 10:00:00', -1),
    ('11111111-1111-1111-1111-111111111111', 'assigned', 1001, '2026-06-01 10:02:00',  1);

INSERT INTO demo.tp_trip_state VALUES
    ('11111111-1111-1111-1111-111111111111', 'assigned',  1001, '2026-06-01 10:02:00', -1),
    ('11111111-1111-1111-1111-111111111111', 'completed', 1001, '2026-06-01 10:40:00',  1);

-- До merge видны все строки
SELECT 'raw' AS mode, *
FROM demo.tp_trip_state
ORDER BY updated_at, Sign;

-- Актуальная картина
SELECT 'final' AS mode, trip_id, status, driver_id, updated_at, Sign
FROM demo.tp_trip_state
FINAL
WHERE Sign = 1;

-- Без FINAL: свертка через sum(Sign) (паттерн отчётов)
SELECT
    trip_id,
    anyLast(status) AS status_any, -- иллюстративно; лучше FINAL для статуса
    sum(Sign) AS sign_sum
FROM demo.tp_trip_state
GROUP BY trip_id;

OPTIMIZE TABLE demo.tp_trip_state FINAL;

SELECT 'after_optimize' AS mode, *
FROM demo.tp_trip_state
ORDER BY trip_id;
