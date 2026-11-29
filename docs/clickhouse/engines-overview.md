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

**Distributed** (распределённый движок — прокси без локальных facts) — при `SELECT` рассылает подзапросы на шарды кластера **ClickHouse**, при `INSERT` маршрутизирует строки по **sharding key** (ключу шардирования). См. [keeper-and-replication.md](./keeper-and-replication.md).

```sql
CREATE TABLE polylake.tp_trips_all AS polylake.tp_trips_local
ENGINE = Distributed('polylake_cluster', 'polylake', 'tp_trips_local', cityHash64(trip_id));
```

| Вопрос | Ответ |
|--------|--------|
| Хранит ли данные? | Нет (только метаданные/опциональная disk queue) |
| Где живут facts? | Локальные `*MergeTree` на репликах |
| global aggregations | частичная агрегация на шардах + merge на инициаторе |

**TransitPulse:** ad-hoc по всем городам — `SELECT … FROM tp_trips_all`; ingest — INSERT в Distributed или MV с целевым local.

Runnable (кластерный блок): [`24_distributed_and_replicated.sql`](../../clickhouse/sql/24_distributed_and_replicated.sql)

---

## Replicated* (на шардах)

Парный слой с Distributed — локальные таблицы `ENGINE = ReplicatedMergeTree` / `ReplicatedReplacingMergeTree` / … Несколько копий одного шарда, координация через **Keeper**. Distributed не заменяет репликацию и наоборот.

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

**MarketPulse:** редкий pull прайсинга; лучше **Dictionary** (словарь — in-memory справочник для `dictGet`) HTTP для lookup.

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

Сегодня чаще предпочитают **Dictionary** (словарь — in-memory справочник для `dictGet`) или обычный MergeTree + hash join. Join engine знайте как legacy/спецслучай.

---

## Kafka / PostgreSQL / MySQL / …

- **Kafka** — [kafka-engine.md](./kafka-engine.md)
- **Iceberg** — ниже и [iceberg-read.md](./iceberg-read.md)
- **PostgreSQL** (**stub** (заглушка — учебный federated-движок без полного OLTP-стенда) / federated) — engine читает/пишет во внешний PostgreSQL (реляционная СУБД) через сеть; подходит для редких JOIN dimensions, не для переливки всего MarketPulse OLTP.

```sql
-- Локальный стенд: нужен доступный PostgreSQL; иначе только как учебный DDL
CREATE TABLE polylake.pg_sellers_stub
(
    seller_id UInt64,
    name String
)
ENGINE = PostgreSQL('postgres:5432', 'market', 'sellers', 'ch_reader', 'secret');
```

Риски: latency, пушдаун ограничен, нагрузка на OLTP. В PolyLake — **Dictionary** или CDC → MergeTree вместо живого federated SELECT на фактах.

**MySQL** engine — аналогичная идея. На собеседовании: «знаю, но на **hot path** (горячем пути) не использую».

---

## Iceberg engine и S3 lake

**Apache Iceberg** — open table format (табличный формат озера) для **data lake** (озеро данных). В ClickHouse:

1. Table function `iceberg('s3://…')` / `icebergS3` — read (и по версии write)
2. Engine **Iceberg** — зарегистрированная таблица в **REST catalog** (каталог метаданных по HTTP)

```sql
SELECT count()
FROM iceberg('http://minio:9000/polylake/warehouse/mp_orders/', 'Parquet');
```

| S3 engine table | Iceberg |
|-----------------|---------|
| файлы по glob | снимки, schema evolution |
| нет транзакций lake | **snapshot** (снимок) id, **time travel** (путешествие во времени) |
| one-off export SensorGrid | канонический **cold path** (холодный путь) PolyLake |

**cold path** (холодный путь — озеро Iceberg на MinIO, не realtime CH): Spark → Iceberg на MinIO; ClickHouse для ад-hoc и сверки с MarketPulse витринами.

См. [iceberg-read.md](./iceberg-read.md).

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
