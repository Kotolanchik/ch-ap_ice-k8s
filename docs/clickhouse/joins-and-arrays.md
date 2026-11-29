# JOIN-алгоритмы, ARRAY JOIN и вложенные структуры

## Концепция

ClickHouse оптимизирован под сканы и агрегаты; **JOIN — не «бесплатный» как в OLTP**. Выбор алгоритма, размера правой таблицы и альтернатив (**dictionary** (словарь — `dictGet` без JOIN), denormalization, **MV** (материализованное представление)) — частая тема собесов.

**SensorGrid** даёт лучшие примеры массивов: пакет измерений `Array(Float32)`, теги `Array(String)`, `Map`, `Nested`.

---

## JOIN algorithms

Управление: `SET join_algorithm = '...'` или `join_algorithm` в профиле.

| Algorithm | Идея | Когда |
|-----------|------|-------|
| `hash` | hash-таблица правой стороны в памяти | правая помещается в RAM |
| `parallel_hash` | параллельный hash | большие, но всё ещё in-memory |
| `partial_merge` | sort-merge подобный | память ограничена |
| `full_sorting_merge` | полная сортировка | специфичные кейсы |
| `grace_hash` | hash с spill на диск | большие JOIN, CH новых версий |
| `auto` | выбор оптимизатором | дефолт в современных версиях |

```sql
SET join_algorithm = 'grace_hash';

SELECT
    o.order_id,
    o.amount,
    c.category_name
FROM demo.mp_orders AS o
ANY LEFT JOIN demo.mp_sku_dim AS c
    ON o.sku_id = c.sku_id
WHERE o.created_at >= today() - 7;
```

### ANY / ALL / SEMI / ANTI

- `ANY LEFT JOIN` — одна строка справа на ключ (быстро, «как dictionary»)
- `ALL` — классический разворот (опасно раздувает)
- `SEMI` / `ANTI` — полусоединения для существования

**MarketPulse:** enrichment заказа категорией → `ANY LEFT` или `dictGet`.

---

## Когда JOIN vs Dictionary vs denorm

| Подход | Плюсы |
|--------|-------|
| `dictGet` | самый дешёвый lookup стабильных dim |
| ANY JOIN маленькой dim | гибче словаря, всё ещё ок |
| Денормализация в fact при INSERT | лучший runtime SELECT |
| Тяжёлый ALL JOIN двух огромных фактов | часто redesign |

Правило интервью: «большие факты между собой не джойню без шардовой стратегии / prep».

---

## ARRAY JOIN

Разворачивает массив в строки.

```sql
-- SensorGrid: пакет из 10 измерений температуры за один poll
CREATE TABLE demo.sg_packet
(
    device_id UInt64,
    ts DateTime,
    temps Array(Float32),
    channels Array(LowCardinality(String))
)
ENGINE = MergeTree
ORDER BY (device_id, ts);

SELECT
    device_id,
    ts,
    channel,
    temp
FROM demo.sg_packet
ARRAY JOIN
    temps AS temp,
    channels AS channel;
```

Параллельный ARRAY JOIN нескольких массивов — **по индексам**; длины должны совпадать (или используйте `arrayZip`).

`LEFT ARRAY JOIN` сохраняет строку, если массив пуст.

### Типичные функции массивов

| Функция | Смысл |
|---------|-------|
| `arrayMap` | преобразование |
| `arrayFilter` | фильтр элементов |
| `arraySum` / `arrayAvg` | агрегаты по массиву без разворота |
| `arrayJoin` функция | как ARRAY JOIN в SELECT списке |
| `indexOf` / `has` | поиск элемента |

```sql
SELECT
    device_id,
    arrayAvg(temps) AS avg_temp,
    arrayMax(temps) AS max_temp
FROM demo.sg_packet
WHERE has(channels, 'exhaust');
```

Часто **без** ARRAY JOIN быстрее, если нужна только агрегата по массиву.

---

## Map и Nested

### Map

```sql
CREATE TABLE demo.sg_metrics_map
(
    device_id UInt64,
    ts DateTime,
    metrics Map(String, Float32)
)
ENGINE = MergeTree
ORDER BY (device_id, ts);

SELECT
    device_id,
    metrics['temp'] AS temp,
    metrics['humidity'] AS humidity
FROM demo.sg_metrics_map;
```

Гибкие схемы IoT; цена — менее жёсткая типизация колонок.

### Nested

```sql
CREATE TABLE demo.sg_nested
(
    device_id UInt64,
    ts DateTime,
    readings Nested(
        name String,
        value Float32
    )
)
ENGINE = MergeTree
ORDER BY (device_id, ts);
-- Фактически колонки readings.name, readings.value как Array
```

`ARRAY JOIN readings` разворачивает вложенность.

---

## TransitPulse / MarketPulse примеры

**TransitPulse:** массив waypoint координат — хранить `Array(Tuple(Float64, Float64))` или два массива lat/lon; для аналитики ETA чаще преагрегировать длину маршрута при INSERT.

**MarketPulse:** `Array(UInt64)` — список sku в заказе; `ARRAY JOIN items` для per-SKU выручки, либо уже flattened fact `order_items`.

```sql
SELECT
    sku_id,
    sum(qty) AS units
FROM demo.mp_orders_wide
ARRAY JOIN
    sku_ids AS sku_id,
    qtys AS qty
GROUP BY sku_id
ORDER BY units DESC
LIMIT 20;
```

---

## Настройки JOIN (полезно знать)

- `max_bytes_in_join`
- `join_use_nulls`
- `partial_merge_join_optimizations`
- `allow_experimental_join_condition` (версионно)
- `join_algorithm`

При OOM на JOIN: уменьшить правую сторону, dictionary, grace_hash, prep-агрегация.

---

## Вопросы на собеседовании

- Какие join_algorithm знаете?
- Чем ANY JOIN отличается от ALL?
- Когда dictGet лучше JOIN?
- Что делает ARRAY JOIN?
- Как посчитать avg по Array без разворота?
- Map vs отдельные колонки в IoT?
- Чем опасен JOIN двух огромных факт-таблиц?
- Пример SensorGrid пакета измерений.
- LEFT ARRAY JOIN — зачем?
- Как денормализация спасает дашборды MarketPulse?

## Связанные документы

- [dictionaries.md](./dictionaries.md)
- [settings-and-profiles.md](./settings-and-profiles.md)
- [materialize-views.md](./materialize-views.md)
