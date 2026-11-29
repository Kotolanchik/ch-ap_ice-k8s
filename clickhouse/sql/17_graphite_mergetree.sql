-- =============================================================================
-- 17_graphite_mergetree.sql — GraphiteMergeTree (rollup метрик по правилам Graphite)
-- Зачем: хранить time-series пути (Path/Time/Value) с автоматической свёрткой.
-- Домен: SensorGrid
-- =============================================================================


CREATE DATABASE IF NOT EXISTS polylake;

DROP TABLE IF EXISTS polylake.sg_graphite_metrics;

CREATE TABLE polylake.sg_graphite_metrics
(
    Path String,
    Time DateTime,
    Value Float64,
    Version UInt32
)
-- Имя секции из clickhouse/docker/config.d/graphite_rollup.xml
ENGINE = GraphiteMergeTree('graphite_rollup')
ORDER BY (Path, Time);

-- Минутные точки как в Graphite: sensor.site01.temp
INSERT INTO polylake.sg_graphite_metrics VALUES
    ('sensor.site01.temp', '2026-03-01 10:00:00', 21.5, 1),
    ('sensor.site01.temp', '2026-03-01 10:01:00', 21.6, 1),
    ('sensor.site01.temp', '2026-03-01 10:02:00', 21.4, 1),
    ('sensor.site02.humidity', '2026-03-01 10:00:00', 55.0, 1),
    ('sensor.site02.humidity', '2026-03-01 10:01:00', 54.5, 1);

SELECT Path, Time, Value
FROM polylake.sg_graphite_metrics
ORDER BY Path, Time;

-- После настройки graphite_rollup в config.d — OPTIMIZE сольёт старые интервалы
OPTIMIZE TABLE polylake.sg_graphite_metrics FINAL;

SELECT
    partition,
    name,
    rows,
    bytes_on_disk
FROM system.parts
WHERE database = 'polylake' AND table = 'sg_graphite_metrics' AND active;