-- =============================================================================
-- 22_async_inserts.sql — async_insert (асинхронная вставка) и батчинг мелких INSERT
-- Зачем: HTTP ping от устройств не создавать тысячу parts; буфер на стороне сервера.
-- Домен: SensorGrid
-- =============================================================================


CREATE DATABASE IF NOT EXISTS polylake;

DROP TABLE IF EXISTS polylake.sg_async_ping;

CREATE TABLE polylake.sg_async_ping
(
    device_id UInt64,
    ts DateTime64(3),
    payload String
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (device_id, ts);

-- Один «крупный» батч (рекомендуемый путь)
INSERT INTO polylake.sg_async_ping
SELECT
    number AS device_id,
    now64(3) AS ts,
    concat('batch-', toString(number)) AS payload
FROM numbers(5000);

-- Имитация мелких вставок через async_insert на сессии
INSERT INTO polylake.sg_async_ping
SETTINGS
    async_insert = 1,
    wait_for_async_insert = 1,
    async_insert_busy_timeout_ms = 1000
VALUES
    (999001, now64(3), 'single-point-1');

INSERT INTO polylake.sg_async_ping
SETTINGS
    async_insert = 1,
    wait_for_async_insert = 1,
    async_insert_busy_timeout_ms = 1000
VALUES
    (999002, now64(3), 'single-point-2');

SELECT
    device_id,
    count() AS events
FROM polylake.sg_async_ping
WHERE device_id >= 999000
GROUP BY device_id
ORDER BY device_id;

-- JSONEachRow через table function format() — безопасно в --multiquery
-- (голый INSERT ... FORMAT JSONEachRow съедает следующие statements как тело)
INSERT INTO polylake.sg_async_ping
SELECT *
FROM format(JSONEachRow, '{"device_id":888,"ts":"2026-07-01 12:00:00.000","payload":"json-row"}');

SELECT count() AS total_rows
FROM polylake.sg_async_ping;

SELECT
    count() AS parts,
    sum(rows) AS rows
FROM system.parts
WHERE database = 'polylake' AND table = 'sg_async_ping' AND active;