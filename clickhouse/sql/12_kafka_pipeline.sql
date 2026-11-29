-- 12 Kafka engine + MV (TransitPulse)
-- Работает при доступном Redpanda (kafka://redpanda:9092 из docker-сети).
-- Если Kafka недоступна — DDL может упасть; оставьте как шаблон пайплайна.

CREATE DATABASE IF NOT EXISTS demo;

-- Сырой поток
CREATE TABLE IF NOT EXISTS demo.kafka_trips
(
    trip_id String,
    route_id String,
    fare_rub Float64,
    started_at String,
    status String
)
ENGINE = Kafka
SETTINGS
    kafka_broker_list = 'redpanda:9092',
    kafka_topic_list = 'transitpulse.trips',
    kafka_group_name = 'ch_transitpulse_trips',
    kafka_format = 'JSONEachRow',
    kafka_num_consumers = 1;

CREATE TABLE IF NOT EXISTS demo.trips_from_kafka
(
    trip_id String,
    route_id String,
    fare_rub Float64,
    started_at DateTime,
    status LowCardinality(String),
    _ingested_at DateTime DEFAULT now()
)
ENGINE = MergeTree
ORDER BY (route_id, started_at);

CREATE MATERIALIZED VIEW IF NOT EXISTS demo.mv_kafka_trips TO demo.trips_from_kafka AS
SELECT
    trip_id,
    route_id,
    fare_rub,
    parseDateTimeBestEffort(started_at) AS started_at,
    status
FROM demo.kafka_trips;

-- Проверка (после публикации генератором с --kafka localhost:19092)
-- SELECT count(), max(_ingested_at) FROM demo.trips_from_kafka;
SELECT 'kafka pipeline DDL ready' AS status;
