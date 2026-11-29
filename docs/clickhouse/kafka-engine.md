# Kafka Engine и пайплайн MV

## Концепция

Движок **Kafka** (Kafka engine — таблица-потребитель топика, consumer-обёртка) в ClickHouse не хранит данные локально как MergeTree, а читает из топика при `SELECT` (и при работе **Materialized View** (MV — материализованное представление на INSERT), которая непрерывно делает такой SELECT).

Канонический паттерн PolyLake (**TransitPulse** trip events):

```
Kafka topic: transitpulse.trip_events
        │
        ▼
ENGINE = Kafka (...)     ← «виртуальная» таблица
        │
        │  MATERIALIZED VIEW
        ▼
MergeTree / Replacing / Aggregating   ← долговременное хранение
```

Runnable: [`clickhouse/sql/12_kafka_pipeline.sql`](../../clickhouse/sql/12_kafka_pipeline.sql)

---

## Создание Kafka-таблицы

```sql
CREATE TABLE demo.tp_kafka_trips
(
    trip_id UUID,
    city_id UInt16,
    driver_id UInt64,
    event_type LowCardinality(String),
    ts DateTime64(3),
    payload String
)
ENGINE = Kafka
SETTINGS
    kafka_broker_list = 'kafka:9092',
    kafka_topic_list = 'transitpulse.trip_events',
    kafka_group_name = 'ch_tp_trips',
    kafka_format = 'JSONEachRow',
    kafka_num_consumers = 2,
    kafka_max_block_size = 65536,
    kafka_skip_broken_messages = 10;
```

Затем MV:

```sql
CREATE TABLE demo.tp_trips_raw
(
    trip_id UUID,
    city_id UInt16,
    driver_id UInt64,
    event_type LowCardinality(String),
    ts DateTime64(3),
    payload String
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (city_id, ts, trip_id);

CREATE MATERIALIZED VIEW demo.mv_tp_kafka_trips
TO demo.tp_trips_raw
AS
SELECT trip_id, city_id, driver_id, event_type, ts, payload
FROM demo.tp_kafka_trips;
```

Без MV `SELECT` из Kafka-таблицы **сдвигает offset** consumer group — одноразовое чтение. В проде почти всегда MV → MergeTree.

---

## Важные settings

| Setting | Смысл |
|---------|-------|
| `kafka_broker_list` | брокеры |
| `kafka_topic_list` | топики (можно несколько) |
| `kafka_group_name` | consumer group |
| `kafka_format` | JSONEachRow, Avro, Protobuf, CSV… |
| `kafka_num_consumers` | параллелизм (≤ partitions) |
| `kafka_max_block_size` | размер блока вставки в MV |
| `kafka_poll_timeout_ms` | таймаут poll |
| `kafka_skip_broken_messages` | сколько битых сообщений пропускать |
| `kafka_commit_every_batch` | семантика commit |
| `kafka_thread_per_consumer` | потоки |

Schema registry / Avro — отдельная настройка формата и путей к схеме (версионно-зависимо).

---

## Exactly-once: caveats (обязательный блок для собеса)

ClickHouse Kafka engine **по умолчанию at-least-once**:

1. Прочитали batch из Kafka  
2. MV вставила в MergeTree  
3. Commit offset  

Если краш между 2 и 3 → **повторная вставка** тех же сообщений.

Следствия для TransitPulse:

- Сырые события могут дублироваться → дедуп по `event_id` / ReplacingMergeTree / uniq в витринах
- Идемпотентные агрегаты (sum кликов) исказятся без дедупа
- «Exactly-once end-to-end» обычно = **at-least-once ingest + идемпотентный sink** (или внешние транзакционные системы)

Не обещайте на собеседовании «Kafka engine даёт exactly-once как Kafka Streams EOS» без оговорок.

Дополнительно:

- Несколько MV с одной Kafka-таблицы — опасный антипаттерн (один consumer stream)
- Смена `kafka_group_name` → чтение с earliest/latest по политике
- Ребаланс consumer group → кратковременные дубли/лаги

---

## Мониторинг пайплайна

```sql
SELECT * FROM system.kafka_consumers;

SELECT
    database, table,
    num_messages_read,
    last_exception
FROM system.tables
WHERE engine = 'Kafka';
```

Также: лаг в Kafka (`kafka-consumer-groups.describe`), `system.raw_parts`/`parts` рост target-таблицы, `system.query_log` ошибки MV.

См. [system-tables.md](./system-tables.md), [monitoring.md](./monitoring.md).

---

## Трансформации в MV

Часто в MV делают:

- парсинг JSON (`JSONExtract*`)
- нормализацию типов
- `dictGet` зоны/водителя
- отсев мусора `WHERE event_type != ''`
- pre-agg в Summing/Aggregating

**TransitPulse пример:**

```sql
CREATE MATERIALIZED VIEW demo.mv_tp_trips_enriched
TO demo.tp_trips_enriched
AS
SELECT
    trip_id,
    city_id,
    driver_id,
    event_type,
    ts,
    dictGet('demo.zones_dict', 'zone_name', city_id) AS zone_name
FROM demo.tp_kafka_trips
WHERE event_type IN ('started', 'completed', 'cancelled');
```

---

## Альтернативы Kafka Engine

| Подход | Плюсы | Минусы |
|--------|-------|--------|
| Kafka Engine + MV | нативно, мало кода | at-least-once, ops в CH |
| Vector / NiFi / Flink → CH | богатый ETL | больше компонентов |
| clickhouse-kafka-connect | экосистема Connect | отдельный ops |
| HTTP batch insert | простота | нет consumer lag модели |

В PolyLake для интервью-стенда — Kafka Engine + MV как эталон.

---

## Связь с Iceberg

**Hot path** (горячий путь): Kafka → CH.  
**Cold path** (холодный путь): Kafka → Spark → Iceberg (MinIO).  
Сверка: периодический `iceberg()` vs CH витрины.

См. [iceberg-read.md](./iceberg-read.md).

---

## Вопросы на собеседовании

- Где физически хранятся данные Kafka-таблицы?
- Зачем нужен MV поверх Kafka engine?
- Почему это at-least-once, а не exactly-once?
- Как дедуплицировать trip events в TransitPulse?
- Что будет, если сделать два MV на одну Kafka-таблицу?
- Как выбрать `kafka_num_consumers`?
- Как пропускать битый JSON?
- Чем `kafka_group_name` критичен при редеплое?
- Как мониторить лаг и ошибки consumer?
- Когда вынесете ingest из CH в Flink?

## Связанные артефакты

- SQL: [`12_kafka_pipeline.sql`](../../clickhouse/sql/12_kafka_pipeline.sql)
- [materialize-views.md](./materialize-views.md), [keeper-and-replication.md](./keeper-and-replication.md)
