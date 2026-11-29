# Materialized Views в ClickHouse

## Концепция

**Materialized View (MV)** в классическом ClickHouse — это не «кэш запроса», а **триггер на INSERT**: при вставке в исходную таблицу блоки MV дополнительно пишут результат `SELECT` в целевую таблицу.

Два больших класса:

| Тип | Как работает | Когда |
|-----|--------------|-------|
| **Incremental MV** (`CREATE MATERIALIZED VIEW … TO dest AS SELECT`) | На каждый INSERT в source | Потоковые агрегаты, Kafka pipeline |
| **Refreshable MV** (`REFRESH EVERY …`) | Периодический полный/инкрементальный пересчёт по расписанию | Витрины, где проще пересчитать окно |

Путать с Ordinary View (`CREATE VIEW`) нельзя: ordinary — только сохранённый SELECT.

---

## Incremental Materialized View

```sql
CREATE MATERIALIZED VIEW demo.mv_sg_hour
TO demo.sg_hour_agg
AS
SELECT
    toStartOfHour(ts) AS hour,
    site_id,
    avgState(temp) AS temp_avg,
    uniqState(device_id) AS sensors_uniq
FROM demo.sg_telemetry_raw
GROUP BY hour, site_id;
```

Свойства:

- Срабатывает **только на новые INSERT** в `sg_telemetry_raw` (не на уже лежащие данные — для бэкфилла нужен ручной `INSERT SELECT`)
- `GROUP BY` в MV агрегирует **внутри одного блока вставки**, дальше AMT мержит states между блоками
- Падение MV может повлиять на успешность INSERT (зависит от настроек / `ignore_materialized_views_with_dropped_target_table` и т.п.)

**SensorGrid:** сырая телеметрия → часовые states в AggregatingMergeTree.

Runnable: [`clickhouse/sql/03_aggregating_mergetree_mv.sql`](../../clickhouse/sql/03_aggregating_mergetree_mv.sql)

---

## AggregatingMergeTree + State / Merge

Комбинаторы:

| Запись | Чтение | Смысл |
|--------|--------|-------|
| `avgState(x)` | `avgMerge(state)` | среднее |
| `uniqState(x)` | `uniqMerge(state)` | approx unique |
| `sumState(x)` | `sumMerge(state)` | сумма как state |
| `quantileState(0.95)(x)` | `quantileMerge(0.95)(state)` | квантили |

`SimpleAggregateFunction` — для ассоциативных функций (`anyLast`, `sum`, `min`, `max`), хранение компактнее, без явных State/Merge в простых случаях.

Чтение:

```sql
SELECT
    hour,
    site_id,
    avgMerge(temp_avg) AS temp,
    uniqMerge(sensors_uniq) AS devices
FROM demo.sg_hour_agg
GROUP BY hour, site_id;
```

Каскад MV: `-MergeState` чтобы писать state во второй уровень агрегации (час → день).

---

## Totalling / Summing patterns («TotallingMV»)

Частый паттерн marketplace:

1. Source: `mp_events` (клики)
2. MV → `SummingMergeTree` с `sum(clicks)`, `sum(impressions)`
3. Либо MV → AMT с `sumState`

**MarketPulse:**

```sql
CREATE TABLE demo.mp_sku_minute
(
    minute DateTime,
    sku_id UInt64,
    clicks UInt64,
    impressions UInt64
)
ENGINE = SummingMergeTree((clicks, impressions))
ORDER BY (sku_id, minute);

CREATE MATERIALIZED VIEW demo.mv_mp_sku_minute
TO demo.mp_sku_minute
AS
SELECT
    toStartOfMinute(ts) AS minute,
    sku_id,
    countIf(event = 'click') AS clicks,
    countIf(event = 'impression') AS impressions
FROM demo.mp_events
GROUP BY minute, sku_id;
```

Это и есть практический «totalling MV»: MV делает pre-agg, SMT досуммировывает на merge.

См. [`15_summing_mergetree.sql`](../../clickhouse/sql/15_summing_mergetree.sql).

---

## Refreshable Materialized Views

Синтаксис (современные версии CH):

```sql
CREATE MATERIALIZED VIEW demo.mv_mp_daily_refresh
REFRESH EVERY 1 HOUR
ENGINE = MergeTree ORDER BY (day, sku_id)
AS
SELECT
    toDate(ts) AS day,
    sku_id,
    count() AS events,
    sum(amount) AS revenue
FROM demo.mp_orders_facts
GROUP BY day, sku_id;
```

Особенности:

- Подходит, когда логика слишком сложна для чисто incremental (джойны справочников, окна)
- Нагрузка периодическими batch-запросами
- Проще рассуждать о консистентности «раз в час пересчитали»

**TransitPulse:** часовой refresh витрины ETA vs actual по городам с джойном к словарю зон.

---

## Kafka + MV pipeline

Канон PolyLake **hot path** (горячий путь ingest):

```
Kafka Engine table (read-only consumer)
        │
        │  CREATE MATERIALIZED VIEW ... TO merge_tree AS SELECT ...
        ▼
   MergeTree / AMT / RMT
```

Без MV данные из Kafka table «не оседают» — Kafka engine читает по pull при SELECT. MV делает SELECT из Kafka-таблицы непрерывно и пишет в хранилище.

См. [kafka-engine.md](./kafka-engine.md) и [`12_kafka_pipeline.sql`](../../clickhouse/sql/12_kafka_pipeline.sql).

---

## MV vs Projections vs Refreshable

| Критерий | Incremental MV | Projection (проекция) | Refreshable MV |
|----------|----------------|------------|----------------|
| Другой ORDER BY | отдельная таблица | встроенно в part | отдельный результат |
| Агрегация | да, в dest | агрегатные проекции ограничены | полный SQL |
| Бэкап/репликация | отдельный объект | вместе с таблицей | отдельный |
| Бэкофилл | INSERT SELECT | `MATERIALIZE PROJECTION` | refresh |
| Kafka sink | идеально | нет | нет |

Подробнее: [projections.md](./projections.md).

---

## Практические ловушки

1. **Бэкофилл забыли** — MV не пересчитает историю.
2. **Тяжёлый SELECT в MV** — тормозит каждый INSERT.
3. **JOIN в incremental MV** — только данные из текущего insert-блока «левой» таблицы; правая должна быть словарём / маленькой / уже в блоке.
4. **Дублирующие MV** на одну сырую таблицу — умножают IO.
5. **Удалили target** — поведение INSERT зависит от настроек.
6. **POPULATE** (устаревший/осторожно) — при создании MV может прочитать всю source; лучше явный бэкофилл.

---

## Паттерны по доменам

### TransitPulse
- Kafka trip_events → MV → `tp_trips_raw` (MergeTree)
- MV → `tp_trips_by_city_hour` (Summing / AMT)
- Collapsing target для статусов — отдельный поток

### MarketPulse
- Events → minute SMT via MV
- Orders CDC → ReplacingMergeTree (иногда без MV, прямой INSERT)
- Словари SKU в SELECT витрин (не обязательно в MV)

### SensorGrid
- Raw → hour AMT via MV
- Hour → day AMT via cascaded MV (`MergeState`)
- TTL на raw, витрины живут дольше

---

## Вопросы на собеседовании

- Чем MV отличается от ordinary VIEW?
- Почему после создания MV старые данные не появились в target?
- Как работают avgState / avgMerge?
- Можно ли JOIN в incremental MV? Какие ограничения?
- Kafka table без MV — где лежат данные?
- Incremental vs Refreshable — критерии выбора?
- Что такое каскадные MV и MergeState?
- Чем Totalling-паттерн на SMT отличается от AMT?
- Как бэкофиллить MV безопаснее для прода?
- MV vs Projection для «другого ORDER BY» без агрегации?

## Связанные артефакты

- SQL: `03`, `12`, `15`
- [kafka-engine.md](./kafka-engine.md), [projections.md](./projections.md), [mergetree-family.md](./mergetree-family.md)
