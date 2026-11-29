# Индексы MergeTree: PRIMARY KEY, ORDER BY, partition, skipping indexes

## Концепция

В ClickHouse под «индексом» чаще всего имеют в виду три разных механизма:

1. **Partition key** (`PARTITION BY`) — отсечение целых директорий parts.
2. **Sorting key / PRIMARY KEY** (`ORDER BY` + опционально `PRIMARY KEY`) — разреженный первичный индекс по гранулам.
3. **Data-skipping indexes** (пропускающие индексы) — дополнительные структуры поверх колонок (minmax, bloom, …).

Путать их — частая ошибка на собеседовании: PRIMARY KEY **не гарантирует уникальность** и **не заменяет** B-tree point lookup по произвольному столбцу.

Runnable: [`19_skipping_indexes.sql`](../../clickhouse/sql/19_skipping_indexes.sql), [`01_mergetree_basics.sql`](../../clickhouse/sql/01_mergetree_basics.sql)

См. физику: [architecture.md](./architecture.md)

---

## ORDER BY vs PRIMARY KEY

| Элемент | Обязателен | Роль |
|---------|------------|------|
| `ORDER BY (a,b,c)` | да | Физическая сортировка строк; основа merges |
| `PRIMARY KEY (a,b)` | нет (default = ORDER BY) | Префикс для sparse index; может быть короче ORDER BY |

Правило: каждый столбец `PRIMARY KEY` должен быть **префиксом** `ORDER BY`, не наоборот.

```sql
CREATE TABLE polylake.tp_trips
(
    city_id UInt16,
    started_at DateTime,
    trip_id UUID,
    fare Decimal(10,2)
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(started_at)
ORDER BY (city_id, started_at, trip_id)
PRIMARY KEY (city_id, started_at);
```

Строки всё ещё отсортированы по `trip_id` внутри `(city, time)`, но в primary index попали только первые два столбца — меньше индекс, чуть грубее отсев по `trip_id`.

**Когда укорачивать PK:** очень широкий `ORDER BY`, а типичный фильтр — по префиксу без последних высококардинальных колонок.

---

## PARTITION BY (ключ партиционирования)

**Partition key** (ключ партиции — выражение `PARTITION BY` для группировки parts) — отдельные «корзины» на диске.

Преимущества:

- `ALTER TABLE … DROP PARTITION` — мгновенное удаление месяца MarketPulse.
- partition pruning в `WHERE` по совместимому выражению.
- независимые merge-очереди.

Риски:

- Слишком много партиций → перегруз metadata / Keeper.
- Высокая кардинальность (`PARTITION BY user_id`) — антипаттерн.

| Домен | Типично |
|-------|---------|
| TransitPulse | `toYYYYMM(started_at)` |
| MarketPulse | `toYYYYMM(created_at)` |
| SensorGrid + короткий TTL | `toYYYYMMDD(ts)` при retention ≤ 90d |

Подробнее: [partitioning-and-keys.md](./partitioning-and-keys.md)

---

## Data-skipping indexes (пропускающие индексы)

Объявляются в DDL после колонок, привязаны к **имени колонки** и **типу индекса**. На каждой грануле строится агрегат; при SELECT, если агрегат **не пересекается** с условием, гранула пропускается.

Общий синтаксис:

```sql
INDEX idx_name expr TYPE type_name(…) GRANULARITY g
```

`GRANULARITY g` — каждые g гранул primary index один «блок» skipping-индекса (не путать с `index_granularity`).

### minmax

Хранит min/max значения выражения на блок гранул.

```sql
INDEX idx_lat lat TYPE minmax GRANULARITY 4
```

**TransitPulse:** геофильтр по `lat`/`lon` при отсутствии их в primary key — ускоряет bbox, но не замена R-tree.

### set(max_rows)

Множество **до N** distinct значений на блок.

```sql
INDEX idx_status status TYPE set(100) GRANULARITY 4
```

Полезно для `LowCardinality` / enum-like с малым числом значений в блоке. При > N distinct — индекс консервативен (хуже отсекает).

### bloom_filter

**Bloom filter** (вероятностная структура «элемент возможно есть») по хэшам значений.

```sql
INDEX idx_driver driver_id TYPE bloom_filter(0.01) GRANULARITY 4
```

**MarketPulse:** точечный `seller_id` / `sku_id`, если они не в начале ORDER BY. False positives возможны → лишнее чтение гранулы, false negatives нет.

### ngrambf_v1

**N-gram Bloom filter** — для подстрок по строкам (n-граммы).

```sql
INDEX idx_comment comment TYPE ngrambf_v1(3, 256, 2, 0) GRANULARITY 4
```

**TransitPulse:** поиск фрагмента в тексте dispute notes (`WHERE comment LIKE '%refund%'`). Нужен разумный размер n и ожидание ложных срабатываний.

### tokenbf_v1

**Token Bloom filter** — по токенам (разбиение по неалфавитным символам).

Поиск по словам, email-частям, SKU-токенам в каталоге MarketPulse.

---

## Материализация skipping index

Индекс в DDL может быть `GRANULARITY` на новых parts сразу. Для старых данных:

```sql
ALTER TABLE … MATERIALIZE INDEX idx_name;
```

Проверка использования:

```sql
EXPLAIN indexes = 1
SELECT …
```

---

## PRIMARY KEY vs skipping index

| | Primary (sparse) | Skipping |
|--|------------------|----------|
| Строится | автоматически | явный DDL |
| По чему | префикс ORDER BY | любая колонка/expr |
| Точность | по гранулам ключа | по типу индекса |
| Стоимость записи | baseline | +CPU/диск на insert |

Skipping **не заменяет** плохой `ORDER BY`. Сначала ключ сортировки под реальные фильтры, потом bloom/set на хвост.

---

## Сценарии PolyLake

**TransitPulse:** `ORDER BY (city_id, started_at, trip_id)` + minmax на `speed` для отчёта «превышения» без полного scan.

**MarketPulse:** bloom на `sku_id` в таблице кликов с ключом `(day, campaign_id)`.

**SensorGrid:** set на `alert_code` при миллиардах строк и редких кодах аварий.

---

## Вопросы на собеседовании

1. Уникален ли PRIMARY KEY?
2. Можно ли PRIMARY KEY длиннее ORDER BY?
3. Чем partition pruning отличается от granule skip?
4. Когда bloom лучше set?
5. Почему ngrambf для LIKE, а не btree?
6. Влияет ли skipping index на INSERT latency?
7. Что покажет `EXPLAIN indexes = 1`?
8. Зачем MATERIALIZE INDEX?
9. Поможет ли bloom по `trip_id`, если фильтр только по `trip_id` без city — возможно, но ORDER BY важнее.
10. Типичная ошибка: partition by high-cardinality — назовите последствия.

## Связанные материалы

- [architecture.md](./architecture.md)
- [partitioning-and-keys.md](./partitioning-and-keys.md)
- [window-and-explain.md](./window-and-explain.md)