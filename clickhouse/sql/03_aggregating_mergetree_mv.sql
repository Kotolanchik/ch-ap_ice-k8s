-- =============================================================================
-- 03_aggregating_mergetree_mv.sql — AggregatingMergeTree (AMT) + MV (материализованное представление)
-- Зачем: инкрементальные агрегаты (State/Merge) без пересчёта всей истории.
-- Домен: SensorGrid (телеметрия)
-- =============================================================================


CREATE DATABASE IF NOT EXISTS demo;

DROP VIEW IF EXISTS demo.mv_sg_hour;
DROP TABLE IF EXISTS demo.sg_hour_agg;
DROP TABLE IF EXISTS demo.sg_telemetry_raw;

CREATE TABLE demo.sg_telemetry_raw
(
    device_id UInt64,
    site_id UInt32,
    ts DateTime,
    temp Float32
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (site_id, device_id, ts);

CREATE TABLE demo.sg_hour_agg
(
    hour DateTime,
    site_id UInt32,
    temp_avg AggregateFunction(avg, Float32),
    sensors_uniq AggregateFunction(uniq, UInt64),
    readings AggregateFunction(count, UInt64)
)
ENGINE = AggregatingMergeTree
PARTITION BY toYYYYMM(hour)
ORDER BY (site_id, hour);

CREATE MATERIALIZED VIEW demo.mv_sg_hour
TO demo.sg_hour_agg
AS
SELECT
    toStartOfHour(ts) AS hour,
    site_id,
    avgState(temp) AS temp_avg,
    uniqState(device_id) AS sensors_uniq,
    countState() AS readings
FROM demo.sg_telemetry_raw
GROUP BY hour, site_id;

-- Сырые точки (два часа, два сайта)
INSERT INTO demo.sg_telemetry_raw VALUES
    (1, 10, '2026-04-01 10:05:00', 21.5),
    (2, 10, '2026-04-01 10:10:00', 22.0),
    (1, 10, '2026-04-01 10:40:00', 22.5),
    (3, 20, '2026-04-01 10:15:00', 18.0),
    (1, 10, '2026-04-01 11:05:00', 23.0),
    (2, 10, '2026-04-01 11:20:00', 23.5);

-- Чтение агрегатов через -Merge
SELECT
    hour,
    site_id,
    avgMerge(temp_avg) AS temp,
    uniqMerge(sensors_uniq) AS devices,
    countMerge(readings) AS n
FROM demo.sg_hour_agg
GROUP BY hour, site_id
ORDER BY site_id, hour;

-- Повторный INSERT в тот же час — states смержатся
INSERT INTO demo.sg_telemetry_raw VALUES
    (4, 10, '2026-04-01 10:50:00', 21.0);

SELECT
    hour,
    site_id,
    avgMerge(temp_avg) AS temp,
    uniqMerge(sensors_uniq) AS devices,
    countMerge(readings) AS n
FROM demo.sg_hour_agg
GROUP BY hour, site_id
ORDER BY site_id, hour;
