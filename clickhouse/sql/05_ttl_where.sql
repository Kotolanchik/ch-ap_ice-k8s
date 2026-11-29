-- =============================================================================
-- 05_ttl_where.sql — TTL DELETE WHERE (условное удаление по severity)
-- Зачем: debug/info живут меньше, чем critical; гибкая политика хранения.
-- Домен: SensorGrid (алерты)
-- =============================================================================


CREATE DATABASE IF NOT EXISTS demo;

DROP TABLE IF EXISTS demo.sg_alerts_ttl;

CREATE TABLE demo.sg_alerts_ttl
(
    device_id UInt64,
    ts DateTime,
    severity LowCardinality(String),
    message String
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (severity, ts, device_id)
TTL
    ts + INTERVAL 30 DAY DELETE WHERE severity = 'debug',
    ts + INTERVAL 180 DAY DELETE WHERE severity = 'info',
    ts + INTERVAL 730 DAY DELETE;

INSERT INTO demo.sg_alerts_ttl VALUES
    (1, now() - INTERVAL 40 DAY,  'debug',    'noisy fan'),
    (1, now() - INTERVAL 10 DAY,  'debug',    'calibration tick'),
    (2, now() - INTERVAL 200 DAY, 'info',     'threshold raised'),
    (2, now() - INTERVAL 20 DAY,  'info',     'maintenance'),
    (3, now() - INTERVAL 10 DAY,  'critical', 'overheat'),
    (3, now() - INTERVAL 800 DAY, 'critical', 'ancient critical');

SELECT severity, count() AS rows
FROM demo.sg_alerts_ttl
GROUP BY severity
ORDER BY severity;

ALTER TABLE demo.sg_alerts_ttl MATERIALIZE TTL;
OPTIMIZE TABLE demo.sg_alerts_ttl FINAL;

-- debug старше 30д и info старше 180д должны уйти; critical древний — тоже (730д)
SELECT 'after_conditional_ttl' AS stage, severity, device_id, ts, message
FROM demo.sg_alerts_ttl
ORDER BY severity, ts;
