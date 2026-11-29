# Партиционирование, ключи и skip indexes

## Концепция

Три слоя раскладки данных MergeTree:

1. **PARTITION BY** — грубое физическое разбиение (отдельные директории parts)
2. **ORDER BY / PRIMARY KEY** — сортировка внутри part + sparse index
3. **Data-skipping indexes** (пропускающие индексы — отсев гранул без полного скана) — minmax, set, ngrambf, bloom

Ошибка на любом слое → full scan, too many parts, или бесполезный индекс.

См. SQL: [`01_mergetree_basics.sql`](../../clickhouse/sql/01_mergetree_basics.sql), [`10_projections.sql`](../../clickhouse/sql/10_projections.sql) (**Projection** (проекция) — альтернативный ORDER BY внутри MergeTree)

---

## PARTITION BY — стратегии

### Типичные выражения

| Выражение | Кардинальность | Кейс |
|-----------|----------------|------|
| `toYYYYMM(ts)` | ~12/год | TransitPulse trips, MarketPulse orders |
| `toYYYYMMDD(ts)` | ~365/год | осторожно на многолетних; ок для короткого TTL SensorGrid |
| `city_id` | десятки–сотни | если DROP по городу и равномерность |
| `(toYYYYMM(ts), city_id)` | произведение | риск взрыва числа партиций |

### Зачем партиции

- `ALTER TABLE … DROP PARTITION` — быстрое удаление месяца
- Независимые merges внутри partition
- Удобный TTL/tiering по возрасту
- Pruning: `WHERE ts >= …` отсекает целые partition

### Сколько партиций держать

Ориентир: **сотни, редко низкие тысячи** активных. Не проектируйте `toYYYYMMDD` + retention 5 лет без TTL (1825 партиций только от даты).

**SensorGrid:** при TTL 90 дней `toYYYYMMDD` ещё терпимо (~90), на годах — нет.

### Антипаттерн: partition by high-cardinality

`PARTITION BY user_id` / `trip_id` → миллионы partitions → смерть метаданных/Keeper.

---

## ORDER BY и кардинальность

Правило префикса фильтров + **low → high cardinality**:

```sql
-- TransitPulse
ORDER BY (city_id, driver_id, ts, trip_id)

-- MarketPulse
ORDER BY (seller_id, toDate(created_at), order_id)

-- SensorGrid
ORDER BY (site_id, device_id, ts)
```

Плохо:

```sql
ORDER BY (ts, city_id)  -- почти уникальный префикс ts → слабый prune по городу
```

### PRIMARY KEY короче ORDER BY

```sql
ORDER BY (city_id, ts, trip_id)
PRIMARY KEY (city_id, ts)
```

Индекс меньше; trip_id только для детерминированной сортировки/уникальности порядка.

### Монотонные ключи и inserts

Вставка строго по возрастанию `ts` даёт хорошую локальность. Хаотичные UUID в префиксе ORDER BY → хуже сжатие и merges.

---

## Sparse index (как объяснить на собесе)

- Данные бьются на **granules** (по умолчанию `index_granularity = 8192` строк)
- Primary index хранит значение ключа для гранулы, не для каждой строки
- `WHERE city_id = 1` пропускает гранулы, где city_id заведомо другой
- Поэтому высокая селективность **в префиксе** критична

`SETTINGS index_granularity = 8192` — редко крутят; иногда меньше для точечных PK lookup (ценой размера индекса).

---

## Data-skipping indexes

```sql
CREATE TABLE demo.tp_trips_idx
(
    trip_id UUID,
    city_id UInt16,
    driver_id UInt64,
    ts DateTime,
    comment String,
    INDEX idx_driver driver_id TYPE minmax GRANULARITY 4,
    INDEX idx_comment comment TYPE tokenbf_v1(1024, 3, 0) GRANULARITY 8
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (city_id, ts, trip_id);
```

| Тип | Когда |
|-----|-------|
| `minmax` | диапазоны по слабо упорядоченной колонке |
| `set(N)` | низкая кардинальность, IN-листы |
| `bloom_filter` / `ngrambf` / `tokenbf` | поиск по тексту, UUID не в ключе |
| `hypothesis` / experimental | знать что бывают |

**GRANULARITY** skip-индекса — в гранулах primary index (множитель), не путать с `index_granularity`.

Цена: место на диске + CPU на INSERT. Не лепите bloom на каждую колонку.

**MarketPulse:** bloom по `promo_code` если часто ищут, а в ORDER BY его нет.  
**SensorGrid:** minmax по `battery_mv`, если фильтруют аномалии.

Материализация на истории:

```sql
ALTER TABLE demo.tp_trips_idx MATERIALIZE INDEX idx_driver;
```

---

## Projections как «второй ключ»

Если нужен второй сильный ORDER BY — см. [projections.md](./projections.md), часто чище, чем skip index на всё.

---

## Выбор схемы под запросы (упражнение)

**TransitPulse дашборд:** фильтр город + сутки + иногда водитель.

```text
PARTITION: toYYYYMM(ts)
ORDER BY:  (city_id, ts, trip_id)
PROJ:      (driver_id, ts)
```

**MarketPulse кабинет продавца:** почти всегда `seller_id`.

```text
PARTITION: toYYYYMM(created_at)
ORDER BY:  (seller_id, created_at, order_id)
```

**SensorGrid device drilldown:**

```text
PARTITION: toYYYYMM(ts)   -- или DD при коротком TTL
ORDER BY:  (device_id, ts)
PROJ:      (site_id, ts)
```

---

## Вопросы на собеседовании

- Зачем PARTITION BY, если есть ORDER BY?
- Почему нельзя партиционировать по user_id?
- Как упорядочить колонки в ORDER BY?
- Что такое granule и sparse index?
- Чем PRIMARY KEY может отличаться от ORDER BY?
- Какие skip indexes знаете и их цена?
- Когда projection лучше bloom filter?
- Сколько партиций считаете здоровым?
- Пример схемы SensorGrid на 90 дней TTL.
- Как DROP PARTITION помогает GDPR/retention?

## Связанные документы

- [mergetree-family.md](./mergetree-family.md)
- [projections.md](./projections.md)
- [ttl-complete.md](./ttl-complete.md)
