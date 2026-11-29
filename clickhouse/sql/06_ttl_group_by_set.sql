-- =============================================================================
-- 06_ttl_group_by_set.sql — TTL GROUP BY … SET (rollup — свёртка перед удалением)
-- Зачем: старые точки уплотнить до дневных средних, потом удалить сырые.
-- Домен: SensorGrid
-- =============================================================================


CREATE DATABASE IF NOT EXISTS demo;

DROP TABLE IF EXISTS demo.sg_ttl_rollup;

CREATE TABLE demo.sg_ttl_rollup
(
    device_id UInt64,
    ts DateTime,
    temp Float64,
    humidity Float64
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
-- GROUP BY ключ TTL обязан быть префиксом sorting key (ORDER BY)
ORDER BY (device_id, toStartOfDay(ts), ts)
TTL
    ts + INTERVAL 7 DAY GROUP BY device_id, toStartOfDay(ts)
        SET temp = avg(temp), humidity = avg(humidity), ts = min(ts),
    ts + INTERVAL 180 DAY DELETE;

-- Точки «старше 7 дней» в одном дне у одного device → кандидаты на rollup
INSERT INTO demo.sg_ttl_rollup VALUES
    (10, now() - INTERVAL 10 DAY + INTERVAL 1 HOUR, 20.0, 40.0),
    (10, now() - INTERVAL 10 DAY + INTERVAL 2 HOUR, 22.0, 42.0),
    (10, now() - INTERVAL 10 DAY + INTERVAL 3 HOUR, 24.0, 44.0),
    (10, now() - INTERVAL 1 DAY, 23.0, 41.0),
    (11, now() - INTERVAL 1 DAY, 18.0, 50.0);

SELECT 'before' AS stage, device_id, ts, temp, humidity
FROM demo.sg_ttl_rollup
ORDER BY device_id, ts;

ALTER TABLE demo.sg_ttl_rollup MATERIALIZE TTL;
OPTIMIZE TABLE demo.sg_ttl_rollup FINAL;

SELECT 'after_groupby_ttl' AS stage, device_id, ts, temp, humidity
FROM demo.sg_ttl_rollup
ORDER BY device_id, ts;

-- Ожидание: три старые точки device 10 могли схлопнуться в дневной avg;
-- свежие строки остаются как есть.
