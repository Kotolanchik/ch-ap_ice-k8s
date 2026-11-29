# Projections в ClickHouse

## Концепция

**Projection** — это хранимый «вторичный» вариант данных (или агрегата) **внутри** MergeTree-таблицы: другой `ORDER BY`, опционально агрегация. Оптимизатор может выбрать projection, если запрос выигрывает по чтению.

В отличие от MV:

- не отдельная таблица (проще бэкапы, репликация, TTL таблицы)
- заполняется при INSERT и/или `MATERIALIZE PROJECTION`
- оптимизатор сам решает, использовать ли projection

Runnable: [`clickhouse/sql/10_projections.sql`](../../clickhouse/sql/10_projections.sql)

---

## Когда projections лучше MV

| Сценарий | Лучше projection | Лучше MV |
|----------|------------------|----------|
| Тот же grain, другой ORDER BY | ✅ | избыточно |
| Нужен sink из Kafka | ❌ | ✅ |
| Сложный JOIN / enrichment | ❌ | refreshable MV / ETL |
| Агрегат строго под дашборд | aggregate projection или MV | часто MV + AMT понятнее |
| Команда хочет явный контроль витрины | — | ✅ |
| Минимум объектов в схеме | ✅ | — |

**TransitPulse:** основная таблица `ORDER BY (city_id, ts, trip_id)`, но частый запрос «все поездки водителя» → projection `ORDER BY (driver_id, ts)`.

**MarketPulse:** факты `ORDER BY (seller_id, order_id)`, projection по `buyer_id` для ЛК покупателя.

**SensorGrid:** `ORDER BY (device_id, ts)`, projection `(site_id, ts)` для дашборда площадки.

---

## Синтаксис

```sql
CREATE TABLE demo.tp_trips
(
    trip_id UUID,
    city_id UInt16,
    driver_id UInt64,
    rider_id UInt64,
    ts DateTime,
    fare Decimal(10, 2),
    PROJECTION by_driver
    (
        SELECT *
        ORDER BY (driver_id, ts)
    ),
    PROJECTION revenue_by_city_day
    (
        SELECT
            city_id,
            toDate(ts) AS day,
            sum(fare),
            count()
        GROUP BY city_id, day
    )
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(ts)
ORDER BY (city_id, ts, trip_id);
```

Добавление к существующей таблице:

```sql
ALTER TABLE demo.tp_trips ADD PROJECTION by_rider
(
    SELECT *
    ORDER BY (rider_id, ts)
);

ALTER TABLE demo.tp_trips MATERIALIZE PROJECTION by_rider;
```

Без `MATERIALIZE` новые INSERT заполнят projection, история — нет.

---

## Выбор ORDER BY для projection

Те же правила, что для основной таблицы:

1. Колонки фильтров/равенств в префиксе
2. Низкая → высокая кардинальность
3. Не копировать бесполезный суффикс «на всякий случай»

Примеры:

| Запрос | ORDER BY projection |
|--------|---------------------|
| `WHERE driver_id = ? AND ts BETWEEN …` | `(driver_id, ts)` |
| `WHERE sku_id = ?` агрегаты по дням | aggregate `(sku_id, day)` |
| `WHERE site_id = ? ORDER BY ts` | `(site_id, ts)` |

Если запрос всегда с `city_id` и `driver_id`, префикс `(city_id, driver_id, ts)` может быть лучше «голого» driver_id — зависит от селективности.

---

## `_part_offset`

В новых версиях ClickHouse проекции и механизмы чтения могут опираться на **`_part_offset`** — позицию строки внутри part. Это позволяет связывать строки базовых данных и projection без полного дублирования всех колонок в некоторых режимах (lightweight / parent-child связь в part).

Зачем знать на собеседовании:

- Projection не всегда «полная копия таблицы»; инженерия хранения эволюционирует
- Понимание part-local offsets помогает объяснить, почему MATERIALIZE PROJECTION — операция над parts
- При отладке `system.projection_parts` / parts видно отдельные куски проекций

Практика: не проектируйте вручную `_part_offset` в бизнес-схеме; это внутренний/служебный механизм. Но вопрос «как CH сопоставляет строку базы и projection» — хороший senior-маркер.

```sql
-- Исследовательски (версия-зависимо):
SELECT _part, _part_offset, trip_id
FROM demo.tp_trips
LIMIT 5;
```

---

## Aggregate projections

```sql
PROJECTION agg_city_hour
(
    SELECT
        city_id,
        toStartOfHour(ts) AS hour,
        count(),
        sum(fare)
    GROUP BY city_id, hour
)
```

Оптимизатор может ответить на `SELECT city_id, toStartOfHour(ts), count() … GROUP BY` из projection без чтения сырых строк.

Ограничения:

- не все выражения/джойны поддерживаются
- изменение логики агрегата → DROP/ADD projection + MATERIALIZE
- для сложных pipeline (Kafka, многошаговые states) AMT+MV прозрачнее

---

## Отладка выбора projection

```sql
EXPLAIN indexes = 1
SELECT *
FROM demo.tp_trips
WHERE driver_id = 42
  AND ts >= now() - INTERVAL 1 DAY;
```

Смотрите, упоминается ли projection в плане. Также:

```sql
SELECT * FROM system.projection_parts
WHERE database = 'demo' AND table = 'tp_trips';
```

Настройки: `force_optimize_projection`, `optimize_use_projections`, `max_rows_to_read` для тестов.

---

## Антипаттерны

- Десять проекций «на все WHERE» → раздувание записи и диска
- Projection вместо словаря для измерений
- Забыли MATERIALIZE после ADD на большой таблице
- Aggregate projection + параллельно три MV с тем же grain — дублирование ответственности

---

## Вопросы на собеседовании

- Чем projection отличается от MV?
- Когда выберете MV, несмотря на наличие projections?
- Зачем MATERIALIZE PROJECTION?
- Как выбрать ORDER BY для projection под `WHERE device_id=?`?
- Что такое aggregate projection?
- Что вы знаете про `_part_offset`?
- Как проверить, что оптимизатор взял projection?
- Влияют ли projections на TTL базовой таблицы?
- Пример для TransitPulse и SensorGrid.
- Цена INSERT при наличии N projections?

## Связанные артефакты

- SQL: [`10_projections.sql`](../../clickhouse/sql/10_projections.sql)
- [materialize-views.md](./materialize-views.md), [partitioning-and-keys.md](./partitioning-and-keys.md)
