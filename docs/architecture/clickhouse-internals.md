# ClickHouse изнутри — ментальная модель

Этот файл — **слой mental model** (мысленная модель — как устроена система целиком) для собеседования. Глубина по parts / merges / codecs — в [`docs/clickhouse/architecture.md`](../clickhouse/architecture.md). Здесь — «почему быстро», что критично помнить, и куда идти руками в PolyLake.

**ClickHouse** — колоночная СУБД (система управления базами данных) для **OLAP** (Online Analytical Processing — быстрые агрегации по большим объёмам). В PolyLake это **hot path** (горячий путь — низкая задержка): витрины TransitPulse / MarketPulse / SensorGrid, материализованные представления, TTL.

---

## 1. Columnar vs row — откуда скорость

| | Row-store (строковое хранение, как типичный OLTP) | Columnar (колоночное, ClickHouse) |
|--|---------------------------------------------------|-----------------------------------|
| На диске | строка целиком: id, name, ts, … | каждая колонка — отдельный поток байт |
| `SELECT sum(price) WHERE day = …` | читает почти все колонки строк | читает в основном `price` (+ фильтр) |
| Сжатие | слабее (смешанные типы в строке) | сильнее (однотипные значения подряд) |
| Типичный кейс | точечный UPDATE/SELECT одной строки | сканы, GROUP BY, дашборды |

**Идея на интервью:** аналитика почти всегда трогает *мало колонок × много строк* → колоночный layout + сжатие + отсев кусков данных дают порядок величины ускорения.

```mermaid
flowchart LR
  subgraph Row["Row-store"]
    R1["row1: id,name,price,ts"]
    R2["row2: id,name,price,ts"]
  end
  subgraph Col["Columnar ClickHouse"]
    C1["id.bin"]
    C2["name.bin"]
    C3["price.bin"]
    C4["ts.bin"]
  end
  Q["SELECT sum(price)"] --> C3
```

---

## 2. Parts, granules, sparse index, marks

Данные **не** правятся «на месте». `INSERT` создаёт один или несколько **part** (part — неизменяемый кусок таблицы на диске). Внутри part строки логически режутся на **granule** (гранула — блок ~8192 строк по умолчанию, `index_granularity`).

### Sparse primary index (разреженный первичный индекс)

Это **не** B-tree с записью на каждую строку (как в Postgres). Для каждой гранулы хранится одно значение ключа (обычно минимум первой строки гранулы по `PRIMARY KEY` / префиксу `ORDER BY`).

Чтение запроса:

1. **Partition pruning** — отсечь целые партиции по `PARTITION BY`.
2. По **primary.idx** — найти гранулы, которые *могут* попасть под `WHERE` по префиксу ключа.
3. По **marks** (метки — смещения в сжатых `.bin`) — прыгнуть к нужным байтам колонки и прочитать только выбранные гранулы.

**Правило префикса:** фильтр должен начинаться с левого префикса `ORDER BY`. Иначе индекс почти бесполезен.

```text
ORDER BY (city_id, started_at, trip_id)
✅ WHERE city_id = 7 AND started_at >= …
❌ WHERE trip_id = '…'   -- без city_id индекс не поможет
```

Подробнее: [`docs/clickhouse/architecture.md`](../clickhouse/architecture.md), [`indexes.md`](../clickhouse/indexes.md).

---

## 3. Background merges — зачем сливать parts

**Merge** (слияние — фоновое объединение нескольких parts в больший) — сердце MergeTree.

| Зачем merge | Что даёт |
|-------------|----------|
| Меньше мелких файлов | меньше open/seek, быстрее `SELECT` |
| Пересортировка по `ORDER BY` | данные внутри part упорядочены → индекс работает |
| Логика движка | Replacing / Summing / Collapsing «схлопывают» дубликаты/знаки |
| TTL | удаление / перенос / recompress строк при слиянии |

**Важно для интервью:**

- После `INSERT` в **ReplacingMergeTree** (RMT — движок с дедупликацией по ключу сортировки) дубликаты *ещё видны*, пока merge не прошёл. `FINAL` / явное ожидание merge — отдельная цена.
- **TTL** (Time To Live — срок жизни данных) тоже часто применяется на merge: «данные пропали» ≠ мгновенно после дедлайна.
- Слишком много мелких INSERT → очередь merges → деградация и «слишком много parts».

```mermaid
flowchart LR
  I1[INSERT batch] --> P1[part A]
  I2[INSERT batch] --> P2[part B]
  I3[INSERT batch] --> P3[part C]
  P1 & P2 & P3 --> M[background merge]
  M --> P4[part ABC — sorted, engine rules applied]
```

---

## 4. ORDER BY и partition key — разные роли

| Ключ | Роль | Типичный выбор |
|------|------|----------------|
| **`ORDER BY` / `PRIMARY KEY`** | локальный порядок внутри part + sparse index | то, по чему фильтруют чаще всего (device_id, city_id, ts) |
| **`PARTITION BY`** | грубые «папки» parts; pruning + удобный DROP | день / месяц, не high-cardinality UUID |

- Партиций слишком много (например, по `user_id`) → тысячи parts, боль merges.
- Плохой `ORDER BY` → полный скан гранул даже при узком `WHERE`.

См. [`partitioning-and-keys.md`](../clickhouse/partitioning-and-keys.md).

---

## 5. Почему INSERT нужно батчить

Каждый (почти) INSERT → новый part → работа для merge-пула.

| Антипаттерн | Что происходит |
|-------------|----------------|
| 10 000 INSERT по 1 строке | лавина parts, CPU на merges, медленные SELECT |
| Один INSERT на 10 000–1M строк | мало parts, предсказуемые merges |

Практика PolyLake: Kafka / генераторы / `async_insert` — см. [`inserts.md`](../clickhouse/inserts.md), SQL [`22_async_inserts.sql`](../../clickhouse/sql/22_async_inserts.sql).

---

## 6. Codecs и сжатие (кратко)

Колонки хранятся сжатыми блоками. **Codec** (кодек — алгоритм сжатия/трансформации) выбирают под тип данных.

| Codec | Когда думать |
|-------|----------------|
| **LZ4** | default: быстро читать |
| **ZSTD** | cold / архив, лучше степень сжатия |
| **DoubleDelta**, **Gorilla**, **T64** | timestamps / float метрики / узкие целые (часто цепочкой: `CODEC(DoubleDelta, ZSTD)`) |

Codec не меняет результат `sum()`, но меняет размер на диске и CPU при чтении/записи. Детали — в [`architecture.md`](../clickhouse/architecture.md#сжатие-и-codecs-кодеки).

---

## 7. Что ускоряет запросы и что убивает скорость

**Ускоряет**

- фильтр по префиксу `ORDER BY` + разумный `PARTITION BY`;
- чтение только нужных колонок (колоночность);
- мало крупных parts;
- **projection** (проекция — альтернативное хранение для ускорения), **dictionary** (словарь — справочник в памяти), правильный движок (AMT/RMT);
- PREWHERE / отсев по skipping indexes, когда уместно.

**Убивает**

- мелкие частые INSERT;
- `SELECT *` и лишние тяжёлые колонки;
- `FINAL` на огромных RMT без нужды;
- JOIN огромных фактовых таблиц без словарей / prep;
- фильтр не по префиксу ключа;
- слишком частые **mutation** (мутация — фоновое изменение данных через перепись parts).

---

## 8. Связь с демо PolyLake

| Демо | Что увидеть руками |
|------|-------------------|
| [`clickhouse/sql/01_mergetree_basics.sql`](../../clickhouse/sql/01_mergetree_basics.sql) | CREATE MergeTree, `ORDER BY`, появление parts |
| [`02_replacing_mergetree.sql`](../../clickhouse/sql/02_replacing_mergetree.sql) | дубликаты до/после merge, роль `FINAL` |
| TTL: [`04`](../../clickhouse/sql/04_ttl_delete.sql)–[`09`](../../clickhouse/sql/09_ttl_column.sql) | удаление / условие / disk / recompress — всё завязано на merges |
| [`13_system_tables_playbook.sql`](../../clickhouse/sql/13_system_tables_playbook.sql) | `system.parts`, `system.merges` — «рентген» internals |

Глубже по темам: индекс [`docs/clickhouse/README.md`](../clickhouse/README.md).

---

## Шпаргалка на интервью (5 тезисов)

1. ClickHouse быстрый, потому что **колоночный** + сжатие + **отсев гранул** по sparse index.
2. Данные живут в **immutable parts**; обновление мира — через **background merges**.
3. **`ORDER BY`** = локальный порядок и индекс; **`PARTITION BY`** = грубый pruning и lifecycle.
4. **Батч INSERT** обязателен: part explosion убивает merges и SELECT.
5. RMT/TTL «догоняют» реальность на merge — это модель, а не баг.

## Куда дальше

- Физика: [`../clickhouse/architecture.md`](../clickhouse/architecture.md)
- Движки: [`../clickhouse/mergetree-family.md`](../clickhouse/mergetree-family.md)
- Карта платформы: [`overview.md`](./overview.md)
