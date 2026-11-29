# Оконные функции (WINDOW) и EXPLAIN

## Концепция

**Оконные функции** (window functions) вычисляют агрегат или ранжирование по **набору строк окна**, не схлопывая результат в одну строку GROUP BY. Нужны для скользящих метрик **TransitPulse** (ETA, скользящая средняя скорости) и **MarketPulse** (накопительная выручка продавца).

**EXPLAIN** (объяснение плана — отладка query plan) — какие индексы применились, как устроен **pipeline** (конвейер операторов) выполнения.

Runnable: [`21_window_explain.sql`](../../clickhouse/sql/21_window_explain.sql)

---

## WINDOW clause и OVER

Стандартный SQL-стиль:

```sql
SELECT
    trip_id,
    started_at,
    fare,
    sum(fare) OVER (
        PARTITION BY city_id
        ORDER BY started_at
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS cumulative_fare
FROM polylake.tp_trips;
```

| Элемент | Смысл |
|---------|--------|
| `PARTITION BY` | независимые окна (как GROUP BY, без сжатия) |
| `ORDER BY` | направление фрейма |
| `ROWS` / `RANGE` | физические строки vs логический диапазон значений |
| `ROWS BETWEEN …` | рамка окна |

Именованное окно:

```sql
SELECT …
WINDOW w AS (PARTITION BY device_id ORDER BY ts ROWS BETWEEN 29 PRECEDING AND CURRENT ROW)
…
avg(temp) OVER w
…
```

**SensorGrid:** 30-точечное скользящее среднее `temp` по датчику.

---

## Частые функции

| Функция | Применение |
|---------|------------|
| `row_number()`, `rank()`, `dense_rank()` | топ водителей TransitPulse |
| `lag()` / `lead()` | разница времени между точками GPS |
| `first_value()` / `last_value()` | границы окна |
| `ntile(n)` | квантильные корзины MarketPulse |

Агрегаты с `OVER`: `sum`, `avg`, `count`, `uniq` (осторожно с памятью).

---

## Производительность

Оконные функции часто требуют **сортировки** по `PARTITION BY + ORDER BY`. Если совпадает с физическим `ORDER BY` таблицы — дешевле.

На огромных таблицах pre-aggregate через MV + AggregatingMergeTree может заменить тяжёлые оконные запросы в дашбордах.

Settings:

- `max_bytes_before_external_sort` — spill сортировки
- `max_memory_usage` — оконные uniq дороги

---

## EXPLAIN — режимы

### EXPLAIN (базовый)

```sql
EXPLAIN
SELECT city_id, count()
FROM polylake.tp_trips
WHERE started_at >= '2026-01-01'
GROUP BY city_id;
```

Текстовый план узлов: ReadFromStorage, Aggregating, …

### EXPLAIN indexes = 1

Показывает **pruning** primary / skipping indexes по parts.

```sql
EXPLAIN indexes = 1
SELECT *
FROM polylake.tp_trips
WHERE city_id = 1 AND started_at >= '2026-01-10';
```

Использовать после смены `ORDER BY` или добавления bloom/minmax.

### EXPLAIN PIPELINE

```sql
EXPLAIN PIPELINE
SELECT …;
```

Граф **процессоров** выполнения (потоки, scale), полезно для tuning `max_threads` и join.

### EXPLAIN ESTIMATE, PLAN, AST

Дополнительные режимы в новых версиях — оценка строк, сериализованный plan, дерево AST. На собеседовании достаточно знать **indexes** и **PIPELINE**.

---

## Связка с PolyLake

**TransitPulse:** `lag(ts) OVER (PARTITION BY trip_id ORDER BY ts)` — время между GPS точками для fraud/аномалий.

**MarketPulse:** `sum(revenue) OVER (PARTITION BY seller_id ORDER BY day)` — running total в витрине без self-join.

**SensorGrid:** детект скачка `temp - lag(temp)` в окне.

---

## Вопросы на собеседовании

1. Чем `OVER` отличается от `GROUP BY`?
2. ROWS vs RANGE — пример?
3. Нужна ли сортировка таблицы под окно?
4. Что покажет `EXPLAIN indexes = 1`, если фильтр не по префиксу PK?
5. Когда MV дешевле window?
6. `rank` vs `dense_rank` в топ-N продавцов?
7. Можно ли несколько окон в одном запросе?
8. EXPLAIN PIPELINE — зачем ops?
9. Оконный `uniq` — риск?
10. Как проверить, что bloom_filter реально помог?

## Связанные документы

- [indexes.md](./indexes.md)
- [joins-and-arrays.md](./joins-and-arrays.md)
- [settings-and-profiles.md](./settings-and-profiles.md)