# Типы данных ClickHouse в PolyLake

## Концепция

Выбор типа в ClickHouse влияет на **размер на диске**, **скорость агрегации** и **строгость схемы**. В отличие от гибких JSON-складов, ClickHouse предпочитает явные типы; «полуструктурированность» достигается через `JSON`, `Map`, `Tuple`, но на **hot path** (горячем пути — Kafka/MergeTree в реальном времени) PolyLake типы фиксированы.

Домены:

- **TransitPulse** — UUID поездок, `DateTime64` GPS, `Decimal` тарифы, `LowCardinality` статусы.
- **MarketPulse** — `Decimal` деньги, `Enum` каналы, справочники SKU.
- **SensorGrid** — массивы показаний, `Nullable` пропусков, плотные timestamp.

Runnable: [`18_data_types_demo.sql`](../../clickhouse/sql/18_data_types_demo.sql)

---

## Целые и вещественные (numeric widths)

| Тип | Байт | Когда |
|-----|------|--------|
| `UInt8` … `UInt256` | 1…32 | счётчики, флаги; без отрицательных |
| `Int8` … `Int256` | 1…32 | знаковые метрики |
| `Float32` / `Float64` | 4 / 8 | телеметрия; **не** для денег |
| `BFloat16` | 2 | ML/embeddings (редко в PolyLake) |

Правило: берите **минимальную ширину**, покрывающую диапазон. `UInt64` для `city_id` из 50 городов — пустая трата; `UInt16` достаточно.

**SensorGrid:** `Float32` для температуры на датчике; `Float64` — если накапливаете ошибки в научных рядах.

---

## Decimal (десятичная арифметика)

**Decimal(P, S)** — фиксированная точность: **P** (precision, всего цифр), **S** (scale, дробных). Деньги без ошибок float.

```sql
-- MarketPulse: сумма заказа
amount Decimal(12, 2)
```

Агрегаты `sum(amount)` точны. Для валют с 3 знаками — `Decimal(18, 3)`.

---

## LowCardinality (низкая кардинальность)

**LowCardinality(T)** — словарное кодирование поверх базового типа `T` (часто `String`). Эффективно, когда уникальных значений мало относительно числа строк.

```sql
status LowCardinality(String)  -- completed / cancelled / …
```

**TransitPulse / MarketPulse:** статусы, категории, типы событий.  
Не использовать для high-cardinality (`user_id`, `trip_id`).

Внутри хранится integer-код + глобальный словарь на part; merge перестраивает словари.

---

## Enum (перечисление)

**Enum8** / **Enum16** — именованные константы с числовым backing.

```sql
channel Enum8('web' = 1, 'ios' = 2, 'android' = 3)
```

**MarketPulse:** канал заказа. Ошибка вставки неизвестной строки — исключение (строгая схема). Для эволюции схемы иногда предпочитают `LowCardinality(String)`.

---

## DateTime и DateTime64

| Тип | Разрешение | Кейс |
|-----|------------|------|
| `Date` | день | суточные витрины |
| `DateTime` | секунда | legacy timestamps |
| `DateTime64(precision)` | до наносек | GPS TransitPulse, ingest логов |

Часовой пояс: `DateTime64(3, 'UTC')` vs `'Europe/Moscow'` — согласовать с приложением и `PARTITION BY`.

---

## Nullable (допустимый NULL)

**Nullable(T)** — отдельная маска null на значение. Дороже, чем `T` + sentinel, но удобно для пропусков датчика.

```sql
humidity Nullable(Float32)  -- SensorGrid: датчик не ответил
```

Альтернатива: `DEFAULT` + `NaN` для float (осторожно с агрегатами).

---

## String, FixedString, UUID

- **String** — UTF-8, переменная длина.
- **FixedString(N)** — ровно N байт (хэши фиксированной длины).
- **UUID** — 16 байт; типичный идентификатор поездки TransitPulse.

---

## Array, Tuple, Nested, Map

### Array(T)

```sql
readings Array(Float32)  -- пачка измерений за секунду
```

Функции: `arrayJoin`, `arrayMap`, `arrayReduce`. См. [joins-and-arrays.md](./joins-and-arrays.md).

### Tuple(a T1, b T2, …)

Анонимная структура в одной колонке; удобно для временных вычислений, реже в фактах.

### Nested

Группа колонок с общим префиксом, логически «массив структур»:

```sql
Nested
(
    sensor_id UInt32,
    value Float32
)
```

Физически — несколько колонок-массивов с синхронной длиной. **SensorGrid:** несколько датчиков на устройстве в одном событии.

### Map(K, V)

**Map** — ассоциативный тип ключ→значение в строке.

```sql
tags Map(String, String)  -- произвольные метки MarketPulse
```

Ключи должны быть comparable; для частых lookup — отдельная таблица или **Dictionary** (словарь — `dictGet` без JOIN).

---

## JSON (полуструктурированные данные)

Тип **JSON** (эволюция от `Object('json')`) хранит пути с выведенными подтипами. Хорош для редких полей payload; плох как единственная схема hot path с триллионами строк.

**TransitPulse:** сырой webhook dispute — JSON в cold колонке, горячие поля вынесены в typed columns MV.

Доступ: `JSONExtract`, operator `payload.order_id::UInt64` (синтаксис зависит от версии).

---

## IPv4, IPv6, Geo

`IPv4`, `IPv6` — типизированные адреса. **MarketPulse:** antifraud по IP кликов.

---

## AggregateFunction / SimpleAggregateFunction

Для **AggregatingMergeTree** — не «обычные» типы фактов, а состояния агрегатов. См. [mergetree-family.md](./mergetree-family.md).

---

## Шпаргалка по доменам

| Сущность | Рекомендуемые типы |
|----------|-------------------|
| Trip ID | `UUID` |
| Fare / revenue | `Decimal(12,2)` |
| Status | `LowCardinality(String)` или `Enum8` |
| GPS time | `DateTime64(3,'UTC')` |
| SKU / seller | `UInt64` |
| Device telemetry | `Float32`, `Array(Float32)` |
| Пропуск измерения | `Nullable(Float32)` |
| Произвольные теги | `Map(String,String)` ограниченно |

---

## Вопросы на собеседовании

1. Почему деньги не в `Float64`?
2. `LowCardinality(String)` vs `Enum8` — trade-off?
3. Стоимость `Nullable` относительно обычного типа?
4. Чем `Nested` отличается от нескольких `Array`?
5. Когда `Map` лучше EAV-таблицы в PostgreSQL?
6. Зачем `DateTime64` в TransitPulse вместо `UInt64` unix ms?
7. Можно ли в Array хранить разную длину по строкам — да; Nested — синхронная?
8. Как JSON влияет на ширину схемы и merges?
9. Максимальная ширина UInt в одной колонке?
10. Пример tuple vs отдельные колонки для BI?

## Связанные документы

- [architecture.md](./architecture.md) — codecs
- [joins-and-arrays.md](./joins-and-arrays.md)
- SQL: `18_data_types_demo.sql`