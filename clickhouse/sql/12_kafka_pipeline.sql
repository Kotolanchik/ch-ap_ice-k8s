-- =============================================================================
-- 12_kafka_pipeline.sql — Kafka engine + MV (TransitPulse trip events)
-- Документация: docs/clickhouse/kafka-engine.md
--
-- Самодостаточный режим: эмулируем Kafka-таблицу через обычный MergeTree staging,
-- затем тот же паттерн MV → MergeTree. Блок с ENGINE=Kafka закомментирован —
-- раскомментируйте, когда брокер kafka:9092 доступен в Compose.
-- =============================================================================

CREATE DATABASE IF NOT EXISTS demo;

DROP VIEW IF EXISTS demo.mv_tp_kafka_trips;
DROP TABLE IF EXISTS demo.tp_trips_raw;
DROP TABLE IF EXISTS demo.tp_kafka_trips;

-- --- Вариант с реальным Kafka (раскомментировать в полном стенде) ---
-- CREATE TABLE demo.tp_kafka_trips
-- (
--     trip_id UUID,
--     city_id UInt16,
--     driver_id UInt64,
--     event_type LowCardinality(String),
--     ts DateTime64(3),
--     payload String
-- )
-- ENGINE = Kafka
-- SETTINGS
--     kafka_broker_list = 'kafka:9092',
--     kafka_topic_list = 'transitpulse.trip_events',
--     kafka_group_name = 'ch_tp_trips',
--     kafka_format = 'JSONEachRow',
--     kafka_num_consumers = 1,
--     kafka_skip_broken_messages = 10;

-- Эмуляция источника (для запуска без Kafka)
CREATE TABLE demo.tp_kafka_trips
(
    trip_id UUID,
    city_id UInt16,
    driver_id UInt64,
    event_type LowCardinality(String),
    ts DateTime64(3),
    payload String
)
ENGINE = MergeTree
ORDER BY ts;

CREATE TABLE demo.tp_trips_raw
(
    trip_id UUID,
    city_id UInt16,
    driver_id UInt64,
    event_type LowCardinality(String),
    ts DateTime64(3),
    payload String,
    ingested_at DateTime DEFAULT now()
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (city_id, ts, trip_id);

CREATE MATERIALIZED VIEW demo.mv_tp_kafka_trips
TO demo.tp_trips_raw
AS
SELECT
    trip_id,
    city_id,
    driver_id,
    event_type,
    ts,
    payload
FROM demo.tp_kafka_trips
WHERE event_type IN ('started', 'completed', 'cancelled');

-- «Сообщения из топика»
INSERT INTO demo.tp_kafka_trips VALUES
    (generateUUIDv4(), 1, 1001, 'started',   now64(3), '{"lat":55.75,"lon":37.61}'),
    (generateUUIDv4(), 1, 1001, 'completed', now64(3), '{"fare":350}'),
    (generateUUIDv4(), 2, 2002, 'cancelled', now64(3), '{"reason":"no_driver"}'),
    (generateUUIDv4(), 2, 2002, 'debug',     now64(3), '{"noise":true}');

SELECT 'raw_sink' AS stage, event_type, count() AS n
FROM demo.tp_trips_raw
GROUP BY event_type
ORDER BY event_type;

-- Демо at-least-once: повторная вставка тех же логических событий → дубли
INSERT INTO demo.tp_kafka_trips VALUES
    (toUUID('00000000-0000-0000-0000-000000000001'), 1, 1001, 'started', now64(3), '{}'),
    (toUUID('00000000-0000-0000-0000-000000000001'), 1, 1001, 'started', now64(3), '{}');

SELECT
    trip_id,
    count() AS duplicates
FROM demo.tp_trips_raw
GROUP BY trip_id
HAVING duplicates > 1;

SELECT 'В проде: дедуп через ReplacingMergeTree(event_id) или идемпотентные витрины' AS note;
