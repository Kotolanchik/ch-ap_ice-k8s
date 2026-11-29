-- =============================================================================
-- 21_window_explain.sql — window functions (оконные функции) + EXPLAIN (план запроса)
-- Зачем: накопительные суммы / скользящие avg и разбор, как CH читает данные.
-- Домен: TransitPulse / SensorGrid
-- =============================================================================


CREATE DATABASE IF NOT EXISTS polylake;

DROP TABLE IF EXISTS polylake.tp_window_demo;

CREATE TABLE polylake.tp_window_demo
(
    city_id UInt16,
    trip_id UUID,
    started_at DateTime,
    fare Decimal(10, 2)
)
ENGINE = MergeTree
ORDER BY (city_id, started_at, trip_id);

INSERT INTO polylake.tp_window_demo VALUES
    (1, '11111111-1111-1111-1111-111111111111', '2026-06-01 08:00:00', 100),
    (1, '22222222-2222-2222-2222-222222222222', '2026-06-01 08:30:00', 150),
    (1, '33333333-3333-3333-3333-333333333333', '2026-06-01 09:00:00', 200),
    (2, '44444444-4444-4444-4444-444444444444', '2026-06-01 08:10:00', 80);

-- Именованное окно: накопительная выручка по городу
SELECT
    city_id,
    started_at,
    fare,
    sum(fare) OVER w AS cumulative_fare,
    row_number() OVER w AS rn
FROM polylake.tp_window_demo
WINDOW w AS (
    PARTITION BY city_id
    ORDER BY started_at
    ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
)
ORDER BY city_id, started_at;

-- lag между поездками в городе
SELECT
    city_id,
    started_at,
    lagInFrame(started_at) OVER (PARTITION BY city_id ORDER BY started_at
        ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS prev_ts,
    dateDiff('minute', prev_ts, started_at) AS gap_min
FROM polylake.tp_window_demo
WHERE city_id = 1
ORDER BY started_at;

EXPLAIN indexes = 1
SELECT count(), sum(fare)
FROM polylake.tp_window_demo
WHERE city_id = 1 AND started_at >= '2026-06-01';

EXPLAIN PIPELINE
SELECT
    city_id,
    avg(fare) OVER (PARTITION BY city_id)
FROM polylake.tp_window_demo;