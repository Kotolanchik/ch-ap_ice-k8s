# Фаза 03 — ClickHouse: движки, MV, проекции, словари, запросы

## Цель фазы

Выбирать правильный движок семейства **MergeTree\*** под паттерн данных; строить **материализованные представления** (Materialized View, MV — заранее считаемая таблица по потоку вставок) и **проекции** (Projections — альтернативный порядок хранения внутри таблицы); подключать **словари** (Dictionaries — in-memory lookup для JOIN-замены); уверенно делать JOIN / ARRAY JOIN / WINDOW / EXPLAIN.

## Почему эта фаза сейчас

Спецдвижки (Replacing, Aggregating, Collapsing…) — это MergeTree + правила merge: фундамент фазы 01 обязателен. TTL/мутации (фаза 02) уже дают язык жизненного цикла; здесь добавляем **ускорение чтения и дедуп**. Kafka pipeline (фаза 04) почти всегда = Kafka table + MV → одна из этих таблиц — поэтому MV учим до Kafka.

---

## Чеклист тем

- [ ] ReplacingMergeTree (RMT), Summing, Aggregating (+ State/Merge), Collapsing, VersionedCollapsing, Graphite
- [ ] Incremental MV vs Refreshable MV
- [ ] Projections vs MV: когда что
- [ ] Dictionaries: LAYOUT, lifetime, источники
- [ ] JOIN algorithms, ARRAY JOIN
- [ ] WINDOW functions, EXPLAIN indexes / PIPELINE
- [ ] INSERT / async_insert / форматы (кратко; углубление с Kafka в 04)

---

## Точные файлы

### Документация

| Путь | Тема |
|------|------|
| [`docs/clickhouse/mergetree-family.md`](../clickhouse/mergetree-family.md) | Всё семейство MergeTree* |
| [`docs/clickhouse/engines-overview.md`](../clickhouse/engines-overview.md) | Прочие движки (обзор; Distributed — фаза 04) |
| [`docs/clickhouse/materialize-views.md`](../clickhouse/materialize-views.md) | MV |
| [`docs/clickhouse/projections.md`](../clickhouse/projections.md) | Проекции |
| [`docs/clickhouse/dictionaries.md`](../clickhouse/dictionaries.md) | Словари |
| [`docs/clickhouse/joins-and-arrays.md`](../clickhouse/joins-and-arrays.md) | JOIN / ARRAY JOIN |
| [`docs/clickhouse/window-and-explain.md`](../clickhouse/window-and-explain.md) | WINDOW / EXPLAIN |
| [`docs/clickhouse/inserts.md`](../clickhouse/inserts.md) | Батчинг, async_insert |

### SQL-демо

| Путь | Тема |
|------|------|
| [`clickhouse/sql/02_replacing_mergetree.sql`](../../clickhouse/sql/02_replacing_mergetree.sql) | RMT + FINAL |
| [`clickhouse/sql/03_aggregating_mergetree_mv.sql`](../../clickhouse/sql/03_aggregating_mergetree_mv.sql) | AMT + MV State/Merge |
| [`clickhouse/sql/14_collapsing_mergetree.sql`](../../clickhouse/sql/14_collapsing_mergetree.sql) | CollapsingMergeTree |
| [`clickhouse/sql/15_summing_mergetree.sql`](../../clickhouse/sql/15_summing_mergetree.sql) | SummingMergeTree |
| [`clickhouse/sql/16_versioned_collapsing.sql`](../../clickhouse/sql/16_versioned_collapsing.sql) | VersionedCollapsingMergeTree |
| [`clickhouse/sql/17_graphite_mergetree.sql`](../../clickhouse/sql/17_graphite_mergetree.sql) | GraphiteMergeTree |
| [`clickhouse/sql/10_projections.sql`](../../clickhouse/sql/10_projections.sql) | Projections |
| [`clickhouse/sql/11_dictionaries.sql`](../../clickhouse/sql/11_dictionaries.sql) | Dictionaries (MarketPulse SKU) |
| [`clickhouse/sql/21_window_explain.sql`](../../clickhouse/sql/21_window_explain.sql) | WINDOW + EXPLAIN |
| [`clickhouse/sql/22_async_inserts.sql`](../../clickhouse/sql/22_async_inserts.sql) | async_insert |
| [`clickhouse/sql/27_joins_array_join.sql`](../../clickhouse/sql/27_joins_array_join.sql) | JOIN + ARRAY JOIN |

---

## Hands-on (практика)

### Упражнение A — Матрица движков

Прогони `02`, `03`, `14`, `15`, `16`, `17`. Заполни таблицу:

| Движок | Правило merge | Нужен FINAL/знак? | Домен PolyLake |
|--------|---------------|-------------------|----------------|
| ReplacingMergeTree | | | MarketPulse статусы |
| SummingMergeTree | | | |
| AggregatingMergeTree | | | |
| CollapsingMergeTree | | | TransitPulse споры/коррекции |
| VersionedCollapsing | | | |
| GraphiteMergeTree | | | SensorGrid rollup |

### Упражнение B — MV vs Projection

1. `03_aggregating_mergetree_mv.sql` + статья MV.
2. `10_projections.sql` + статья projections.
3. **Ответь устно (2 мин):** «В TransitPulse дневные агрегаты по городу — MV или Projection? Почему?»

### Упражнение C — Словарь MarketPulse

1. Запусти `11_dictionaries.sql`.
2. **Наблюдай:** LAYOUT и lifetime.
3. **Ответь:** чем `dictGet` лучше JOIN к dim-таблице на каждом запросе? какой риск stale dictionary?

### Упражнение D — JOIN / ARRAY / WINDOW

1. `27_joins_array_join.sql` — найди ARRAY JOIN под SensorGrid-подобные массивы.
2. `21_window_explain.sql` — сравни WINDOW с GROUP BY; прочитай EXPLAIN.
3. `22_async_inserts.sql` — риск `wait_for_async_insert = 0`.

### Упражнение E — Выбор паттерна (карточки)

Для каждой задачи выбери движок/паттерн:

1. Последняя цена SKU при частых обновлениях.
2. Счётчики кликов с суммированием.
3. Отмена строки заказа с «минусовой» записью.
4. Хранение AggregatingState для uniqExact.
5. Downsampling метрик датчиков по правилам Graphite.

---

## Продуктовые сценарии

| Домен | Фокус фазы |
|-------|------------|
| **MarketPulse** | RMT для актуального статуса заказа; Dictionary на SKU/категории (`11`) |
| **TransitPulse** | Collapsing / VersionedCollapsing для корректировок тарифа; MV агрегатов ETA |
| **SensorGrid** | GraphiteMergeTree vs AMT; ARRAY JOIN по измерениям; async_insert от агентов |

---

## Self-check / вопросы к интервью

1. Когда `FINAL` обязателен для RMT и чем он дорог?
2. Incremental MV срабатывает на что именно (INSERT в source)?
3. Можно ли заменить все MV проекциями? обратное?
4. Collapsing без парного знака — что увидит SELECT?
5. Разница VersionedCollapsing и Collapsing.
6. GraphiteMergeTree vs AggregatingMergeTree для SensorGrid.
7. Какие JOIN algorithm'ы знаешь и когда hash join уйдёт в память?
8. async_insert: что теряем при `wait_for_async_insert=0`?

---

## Exit criteria

- [ ] Прогнал SQL: `02`, `03`, `10`, `11`, `14`–`17`, `21`, `22`, `27`
- [ ] Матрица движков заполнена своими словами
- [ ] Чётко сравниваешь MV vs Projection на примере TransitPulse
- [ ] Объясняешь словарь MarketPulse end-to-end
- [ ] Можешь разобрать простой EXPLAIN indexes

**Следующая фаза:** [`04-clickhouse-cluster-kafka-admin-iceberg-read.md`](04-clickhouse-cluster-kafka-admin-iceberg-read.md) — поток из Redpanda, кластер/Keeper, админка.
