# Обзор движков таблиц (не только MergeTree)

## Концепция

Помимо семейства MergeTree, ClickHouse даёт специальные engines для буферов, интеграции, словарей-подобных структур и распределения. На собеседовании важно **когда какой**, а не синтаксис наизусть.

Семейство MergeTree — в [mergetree-family.md](./mergetree-family.md). Здесь — остальные.

---

## Log / TinyLog / StripeLog

| Engine | Особенности |
|--------|-------------|
| **TinyLog** | Простейший: по файлу на колонку, нет параллельного чтения кусков |
| **Log** | Есть «marks», лучше TinyLog на чтении |
| **StripeLog** | Колонки в одном файле полосами |

**Когда:** маленькие справочники на диске, временные таблицы, демо.  
**Не когда:** высокие insert rate, большие факты TransitPulse/SensorGrid.

```sql
CREATE TABLE demo.mp_flags
(
    flag_name String,
    enabled UInt8
)
ENGINE = TinyLog;
```

---

## Memory

Данные только в RAM, при рестарте пусто.

**Когда:** тесты, промежуточные расчёты, очень горячий маленький кэш.  
**SensorGrid:** staging на 1–5 минут перед flush (редко; чаще Buffer).

```sql
CREATE TABLE demo.tmp_calc (x UInt64, y Float64) ENGINE = Memory;
```

---

## Buffer

Пишет в память и периодически сбрасывает в целевую MergeTree — сглаживает мелкие INSERT.

```sql
CREATE TABLE demo.sg_raw ENGINE = MergeTree ORDER BY (device_id, ts) AS
SELECT * FROM demo.sg_raw WHERE 0;

CREATE TABLE demo.sg_raw_buf AS demo.sg_raw
ENGINE = Buffer(
    demo, sg_raw,
    16,            -- num layers
    10, 100,       -- min/max time sec
    10000, 1000000,-- min/max rows
    10000000, 100000000 -- min/max bytes
);
```

Риск: данные в Buffer могут потеряться при crash до flush. Для критичных MarketPulse платежей — осторожно.

---

## Distributed

«Прокси» на шарды. См. [keeper-and-replication.md](./keeper-and-replication.md).

```sql
ENGINE = Distributed(cluster, db, local_table, sharding_key)
```

Сам по себе данные не хранит (кроме опциональной async queue на диск при `internal_replication` настройках/отложенной вставке).

---

## Merge

Читает объединение нескольких таблиц-источников (по регулярке имён), не копируя данные.

```sql
CREATE TABLE demo.tp_trips_all
ENGINE = Merge('demo', '^tp_trips_')
AS demo.tp_trips_2025;
```

**Когда:** ручной sharding по месячным таблицам legacy; аккуратно в новом дизайне.

---

## URL

Читает/пишет по HTTP(S) URL.

```sql
CREATE TABLE demo.ext_http
(
    id UInt64,
    body String
)
ENGINE = URL('https://example.com/data.json', JSONEachRow);
```

**MarketPulse:** редкий pull прайсинга; лучше Dictionary HTTP для lookup.

---

## S3 / File

```sql
-- File в user_files
CREATE TABLE demo.file_csv
(
    sku_id UInt64,
    price Float64
)
ENGINE = File(CSV);

-- S3 / MinIO
CREATE TABLE demo.s3_parquet
(
    device_id UInt64,
    ts DateTime,
    temp Float32
)
ENGINE = S3(
    'http://minio:9000/polylake/exports/sg/*.parquet',
    'minioadmin', 'minioadmin',
    'Parquet'
);
```

**SensorGrid:** выгрузки parquet на MinIO для data science; не замена Iceberg catalog, но удобно для one-off.

Table functions `s3()`, `file()` часто удобнее постоянных таблиц.

---

## Null

Все записи отбрасываются; SELECT пустой. Нужен для бенчмарков и «сухих» MV.

```sql
CREATE TABLE demo.sink_null (x UInt64) ENGINE = Null;

CREATE MATERIALIZED VIEW demo.mv_count_only
TO demo.sink_null
AS SELECT count() FROM demo.tp_kafka_trips;
-- (иллюстративно; обычно считают иначе)
```

---

## Set

Хранит множество значений в памяти для `IN` через semi-join семантику специальной таблицы.

```sql
CREATE TABLE demo.mp_blocked_sku (sku_id UInt64) ENGINE = Set;

SELECT * FROM demo.mp_clicks
WHERE sku_id IN demo.mp_blocked_sku;
```

**MarketPulse:** блок-листы SKU/продавцов.

---

## Join

Специальная таблица для JOIN в памяти (пары ключ-атрибуты).

```sql
CREATE TABLE demo.mp_sku_join
(
    sku_id UInt64,
    category String
)
ENGINE = Join(ANY, LEFT, sku_id);
```

Сегодня чаще предпочитают **Dictionary** или обычный MergeTree + hash join. Join engine знайте как legacy/спецслучай.

---

## Kafka / PostgreSQL / MySQL / …

- **Kafka** — [kafka-engine.md](./kafka-engine.md)
- **PostgreSQL/MySQL** — federated таблицы к OLTP (осторожно с latency)
- **Iceberg** — [iceberg-read.md](./iceberg-read.md)

---

## Быстрая шпаргалка выбора

| Задача | Engine |
|--------|--------|
| Факты OLAP | MergeTree* |
| Мелкие INSERT сгладить | Buffer → MergeTree |
| Кластерный доступ | Distributed + Replicated* |
| Топик событий | Kafka + MV |
| Справочник lookup | Dictionary (не Join engine) |
| One-off Parquet на MinIO | S3 / s3() |
| Lake table | Iceberg |
| Тест без хранения | Null / Memory |
| Крошечный конфиг | TinyLog |

---

## Вопросы на собеседовании

- Чем TinyLog отличается от MergeTree?
- Риски Buffer engine?
- Distributed хранит данные?
- Когда Set engine уместен?
- S3 engine vs Iceberg — разница?
- Зачем Null?
- Merge engine — плюсы/минусы vs партиции?
- Join engine vs dictionary?
- Можно ли Kafka без MV?
- Какой engine для блок-листа SKU в MarketPulse?

## Связанные документы

- [mergetree-family.md](./mergetree-family.md)
- [dictionaries.md](./dictionaries.md)
- [kafka-engine.md](./kafka-engine.md)
