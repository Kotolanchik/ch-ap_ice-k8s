# Семейство MergeTree

## Концепция

**MergeTree** — базовый движок колоночного хранения ClickHouse. Данные пишутся кусками (**parts** (куски — неизменяемые фрагменты на диске)), фоновые **merges** (слияния — склейка и сортировка parts) объединяют части, сортируют по `ORDER BY`, применяют TTL/коллапс/суммирование. Почти все «серьёзные» таблицы PolyLake — MergeTree или его наследники.

Ключевые свойства:

- Разреженные (sparse) primary index по префиксу ключа сортировки
- Партиции (`PARTITION BY`) — физические директории, удобны для DROP PARTITION и TTL
- Фоновые merges — источник и силы (дедуп, агрегация), и «подводных камней» (данные не финализированы сразу)

### PRIMARY KEY vs sorting key (`ORDER BY`)

| Понятие | Синтаксис | Смысл |
|---------|-----------|-------|
| Sorting key | `ORDER BY (a, b, c)` | Физический порядок строк в part; обязателен для MergeTree |
| Primary key | `PRIMARY KEY (a, b)` | Префикс sorting key; sparse index; по умолчанию = `ORDER BY` |
| Partition key | `PARTITION BY expr` | Гранулы хранения на диске (часто `toYYYYMM(ts)`) |

Правило: `PRIMARY KEY` должен быть **префиксом** `ORDER BY`. Можно сделать `ORDER BY (city, user_id, ts)` и `PRIMARY KEY (city, user_id)`, чтобы индекс был короче, а строки внутри города всё равно отсортированы по времени.

Кардинальность в ключе: **от низкой к высокой** (город → пользователь → timestamp), иначе sparse index плохо отсекает данные.

Runnable: [`clickhouse/sql/01_mergetree_basics.sql`](../../clickhouse/sql/01_mergetree_basics.sql)

---

## MergeTree (базовый)

**Когда использовать:** append-only факты, логи, события, где каждая строка — истина «как есть».

**TransitPulse:** сырые GPS-точки и trip_events без дедупликации на уровне движка.

```sql
CREATE TABLE demo.tp_gps
(
    trip_id UUID,
    ts DateTime64(3),
    lat Float64,
    lon Float64,
    speed Float32
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (trip_id, ts);
```

Нет версии, нет Sign, нет автоматического суммирования. Дедуп — на уровне приложения или `ReplacingMergeTree`.

---

## ReplacingMergeTree

**Когда использовать:** CDC / upserts по бизнес-ключу; последняя версия строки побеждает при merge.

- Без версии: произвольная из дубликатов
- С версией `ReplacingMergeTree(ver)`: строка с максимальным `ver`

**Важно:** до merge дубликаты видны. Для чтения «как будто уже смержено»: `FINAL`, `argMax`, или дедуп в MV/запросе. `FINAL` дорогой на больших таблицах.

**MarketPulse:** карточка заказа — статус, сумма, updated_at.

```sql
CREATE TABLE demo.mp_orders
(
    order_id UInt64,
    status LowCardinality(String),
    amount Decimal(12, 2),
    updated_at DateTime
)
ENGINE = ReplacingMergeTree(updated_at)
PARTITION BY toYYYYMM(updated_at)
ORDER BY order_id;
```

Runnable: [`clickhouse/sql/02_replacing_mergetree.sql`](../../clickhouse/sql/02_replacing_mergetree.sql)

**На собеседовании:** «Replacing не даёт транзакционный upsert; это eventual consistency на merges».

---

## SummingMergeTree

**Когда использовать:** заранее известны числовые меры, которые нужно **суммировать** по ключу `ORDER BY`. Нечисловые колонки вне ключа — берётся произвольное значение (обычно избегают или кладут в ключ).

**MarketPulse:** дневные счётчики кликов/показов по SKU.

```sql
CREATE TABLE demo.mp_sku_daily
(
    day Date,
    sku_id UInt64,
    impressions UInt64,
    clicks UInt64,
    revenue Decimal(14, 2)
)
ENGINE = SummingMergeTree((impressions, clicks, revenue))
PARTITION BY toYYYYMM(day)
ORDER BY (day, sku_id);
```

При merge строки с одинаковым `(day, sku_id)` схлопываются, меры суммируются.

Runnable: [`clickhouse/sql/15_summing_mergetree.sql`](../../clickhouse/sql/15_summing_mergetree.sql)

Ограничение: только SUM. Для avg/uniq/quantile → **AggregatingMergeTree**.

---

## AggregatingMergeTree

**Когда использовать:** хранить *aggregate states* (`AggregateFunction` / `SimpleAggregateFunction`), мержить через `-Merge` комбинаторы.

Паттерн PolyLake:

1. Сырые события → Kafka / staging MergeTree
2. Incremental MV пишет `*State` в AMT
3. SELECT с `*Merge` (или `-MergeState` для каскада)

**SensorGrid:** uniq датчиков и avg температуры по часу.

```sql
CREATE TABLE demo.sg_hour_agg
(
    hour DateTime,
    site_id UInt32,
    temp_avg AggregateFunction(avg, Float32),
    sensors_uniq AggregateFunction(uniq, UInt64)
)
ENGINE = AggregatingMergeTree
PARTITION BY toYYYYMM(hour)
ORDER BY (site_id, hour);
```

Runnable: [`clickhouse/sql/03_aggregating_mergetree_mv.sql`](../../clickhouse/sql/03_aggregating_mergetree_mv.sql)

См. также [materialize-views.md](./materialize-views.md).

---

## CollapsingMergeTree

**Когда использовать:** обновления через пары строк с `Sign` = `1` / `-1`. При merge строки с одинаковым ключом и противоположными Sign «схлопываются».

Клиент должен уметь присылать «отмену» старой версии (`Sign = -1`) и новую (`Sign = 1`).

**TransitPulse:** жизненный цикл поездки (created → assigned → completed / cancelled).

```sql
CREATE TABLE demo.tp_trip_state
(
    trip_id UUID,
    status LowCardinality(String),
    driver_id UInt64,
    Sign Int8
)
ENGINE = CollapsingMergeTree(Sign)
ORDER BY trip_id;
```

Чтение без `FINAL` / `sum(Sign)` может показать «фантомы». Часто используют:

```sql
SELECT trip_id, status
FROM demo.tp_trip_state
FINAL
WHERE Sign = 1;
```

Runnable: [`clickhouse/sql/14_collapsing_mergetree.sql`](../../clickhouse/sql/14_collapsing_mergetree.sql)

---

## VersionedCollapsingMergeTree

**Когда использовать:** как Collapsing, но с явным `Version` (версия строки): безопаснее при параллельных апдейтах, out-of-order доставке из Kafka и CDC (Change Data Capture, захват изменений).

```sql
ENGINE = VersionedCollapsingMergeTree(Sign, Version)
ORDER BY trip_id
```

### Алгоритм схлопывания

1. Строки с одинаковым ключом `ORDER BY` группируются на merge.
2. **Version** определяет «свежесть» события: отмена (`Sign = -1`) с меньшей версией не убивает более новую вставку (`Sign = 1`).
3. После схлопывания в группе должна остаться «пара» ±1 согласованных версий или итоговое `Sign = 1`.

| Collapsing | VersionedCollapsing |
|------------|---------------------|
| только Sign | Sign + Version |
| out-of-order рискован | версия из OLTP/binlog |
| проще протокол | чуть сложнее клиент |

**TransitPulse:** спор по поездке (`dispute_opened` → `dispute_won` / `lost`) с параллельными событиями из CRM и Kafka.

Runnable: [`16_versioned_collapsing.sql`](../../clickhouse/sql/16_versioned_collapsing.sql)

---

## GraphiteMergeTree

**GraphiteMergeTree** — специализированный движок для **метрик временных рядов** в духе Graphite (система метрик): на merge **прореживает** (rollup) историю по правилам из конфигурации `graphite_rollup` (чем старше данные — тем грубее агрегация avg/min/max/sum).

```sql
CREATE TABLE polylake.sg_graphite
(
    Path String,
    Time DateTime,
    Value Float64,
    Version UInt32
)
ENGINE = GraphiteMergeTree('config_graphite_rollup')
ORDER BY (Path, Time);
```

Секция в `config.xml` / `config.d`:

```xml
<graphite_rollup>
    <pattern>
        <regexp>^sensor\.(temp|humidity)</regexp>
        <function>avg</function>
        <retention>
            <age>0</age>
            <precision>60</precision>
        </retention>
        <retention>
            <age>3600</age>
            <precision>300</precision>
        </retention>
    </pattern>
</graphite_rollup>
```

**SensorGrid:** legacy путь экспорта метрик как Path=`sensor.site01.temp`; для новых lake-архитектур чаще **AggregatingMergeTree + MV**, но GraphiteMergeTree спрашивают на собеседовании как пример domain-specific engine.

Ограничения: модель Path/Time/Value; не замена произвольной схемы Telemetry.

Runnable: [`17_graphite_mergetree.sql`](../../clickhouse/sql/17_graphite_mergetree.sql)

---

## Replicated* и ReplicatedMergeTree

**ReplicatedMergeTree** (и наследники `ReplicatedReplacingMergeTree`, `ReplicatedAggregatingMergeTree`, …) хранят копию данных на каждой **реплике** (replica) шарда. Метаданные координации — **ClickHouse Keeper** (или ZooKeeper): лог мутаций, очередь merges, leader выборы.

```sql
ENGINE = ReplicatedMergeTree('/clickhouse/tables/{shard}/polylake/tp_trips', '{replica}')
ORDER BY (city_id, started_at, trip_id);
```

| Понятие | Смысл |
|---------|--------|
| ZooKeeper/Keeper path | путь в Keeper для таблицы |
| `{replica}` | имя реплики из макросов |
| `{shard}` | номер шарда |

Сам **ReplicatedMergeTree** не шардирует: шардирование — через **Distributed**. См. [keeper-and-replication.md](./keeper-and-replication.md), SQL `24_distributed_and_replicated.sql` (блок `-- CLUSTER ONLY`).

Типичный PolyLake: 2+ реплики на шард для HA (High Availability, высокая доступность), ingest через Distributed или напрямую на все реплики с `insert_deduplicate`.

---

## ORDER BY / PARTITION BY — практика PolyLake

| Домен | PARTITION BY | ORDER BY | Зачем |
|-------|--------------|----------|-------|
| TransitPulse trips | `toYYYYMM(started_at)` | `(city_id, started_at, trip_id)` | фильтр по городу и времени |
| MarketPulse orders | `toYYYYMM(created_at)` | `(seller_id, order_id)` | витрины продавца |
| SensorGrid telemetry | `toYYYYMMDD(ts)` или `toYYYYMM` | `(device_id, ts)` | point queries по устройству |

Партиций не тысячи вслепую: ориентир **сотни–низкие тысячи** активных частей на таблицу. Слишком мелкие партиции → слишком много parts → давление на merges и ZooKeeper/Keeper.

---

## Сравнительная таблица

| Движок | «Магия» на merge | Типичный SELECT | Риск |
|--------|------------------|-----------------|------|
| MergeTree | нет | обычный | — |
| Replacing | оставляет 1 версию | FINAL / argMax | дубли до merge |
| Summing | SUM мер | sum() без FINAL часто ок | нечисловые поля |
| Aggregating | merge states | -Merge | нельзя писать «сырые» без State |
| Collapsing | Sign ±1 | FINAL / sum(Sign) | нужен протокол клиента |
| VersionedCollapsing | Sign + Version | FINAL | сложнее модель |
| GraphiteMergeTree | rollup по retention | обычный | только time series Path/Value |

---

## Когда что выбирать (дерево решений)

1. Только append фактов → **MergeTree**
2. Upsert по ключу, одна актуальная строка → **ReplacingMergeTree**
3. Только суммы по ключу → **SummingMergeTree**
4. Сложные агрегаты (uniq, avg, quantiles) → **AggregatingMergeTree** + MV
5. Обновления через «отмену+вставку» из приложения → **Collapsing** / **VersionedCollapsing**
6. Нужен другой ORDER BY для тех же данных → смотри **projections**, не второй MergeTree без нужды

---

## Вопросы на собеседовании

- Чем PRIMARY KEY отличается от ORDER BY? Можно ли PRIMARY KEY длиннее ORDER BY?
- Почему после INSERT в ReplacingMergeTree видны дубликаты?
- Когда `FINAL` оправдан, а когда лучше `argMax` / MV?
- Почему SummingMergeTree не подходит для среднего?
- Как CollapsingMergeTree узнаёт, какие строки схлопнуть?
- Сколько партиций «нормально» держать?
- Что такое sparse index и гранула (`index_granularity`, по умолчанию 8192)?
- Зачем в TransitPulse для GPS — MergeTree, а для статуса поездки — Collapsing?
- Как MarketPulse хранит «текущий заказ» vs «суточные метрики SKU»?
- Что произойдёт, если в AggregatingMergeTree вставить обычный Float вместо State?

## Связанные артефакты

- SQL: `01`, `02`, `03`, `14`, `15`, `16`, `17` в `clickhouse/sql/`
- [architecture.md](./architecture.md), [indexes.md](./indexes.md)
- Документы: [ttl-complete.md](./ttl-complete.md), [materialize-views.md](./materialize-views.md), [partitioning-and-keys.md](./partitioning-and-keys.md)
