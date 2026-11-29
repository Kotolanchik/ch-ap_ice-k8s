# Внутренняя архитектура MergeTree: parts, merges, granules, codecs

> **Сначала mental model:** [`docs/architecture/clickhouse-internals.md`](../architecture/clickhouse-internals.md) — колоночность, merges, ORDER BY, батчинг для интервью. Этот файл — углублённая физика MergeTree.

## Концепция

**ClickHouse** — колоночная аналитическая СУБД (система управления базами данных), оптимизированная под OLAP (Online Analytical Processing, онлайн-аналитическую обработку) и агрегаты по большим объёмам. Основной движок хранения — **MergeTree**: строки не обновляются «на месте», а дописываются **кусками** (*parts*), а фоновые **слияния** (*merges*) сжимают и упорядочивают данные.

Понимание физической раскладки — обязательный блок собеседования: без него не объяснить, почему `FINAL` дорогой, почему много мелких INSERT вредны, и как работает разреженный индекс.

---

## Part (кусок данных)

**Part** (part — неизменяемый кусок таблицы на диске) — фрагмент после INSERT. После `INSERT` в таблицу MergeTree обычно появляется новый part (иногда несколько — по числу партиций в блоке).

Структура одного part (упрощённо):

```
part/
  checksums.txt
  columns.txt
  primary.idx          -- sparse primary index
  *.bin                -- сжатые колонки
  *.mrk / *.mrk2       -- marks (смещения)
  count.txt
  partition.dat
```

| Свойство | Смысл |
|----------|--------|
| Иммутабельность | Part не редактируется; UPDATE/DELETE — через мутации или перезапись |
| Имена | `202601_1_1_0` — partition + min/max block + level |
| Active vs outdated | После merge старые parts помечаются outdated и удаляются фоном |

**TransitPulse:** burst GPS от пиковых часов → много мелких parts → очередь merges; батчинг на стороне ingest обязателен.

**SensorGrid:** агент с вставкой раз в секунду без async/batch может раздуть `system.parts` за сутки.

Проверка:

```sql
SELECT partition, name, rows, bytes_on_disk, level, active
FROM system.parts
WHERE database = 'polylake' AND table = 'sg_telemetry' AND active
ORDER BY modification_time DESC
LIMIT 20;
```

---

## Merge (слияние parts)

**Merge** (merge — фоновое слияние parts в один) — процесс, который читает несколько parts, сортирует по `ORDER BY`, применяет логику движка (Replacing / Summing / Collapsing / TTL) и пишет один (или несколько) новых parts.

| Тип merge | Когда |
|-----------|--------|
| Regular | мелкие parts одной партиции |
| TTL merge | истёк TTL по строкам/колонкам |
| Mutate | ALTER UPDATE/DELETE |

Настройки пулов: `background_pool_size`, `background_merges_mutations_concurrency`. При перегрузке растёт `system.merges`, задерживается «финализация» Replacing/Collapsing.

**MarketPulse:** дубликаты заказов в `ReplacingMergeTree` исчезают только после merge — это не баг, а контракт eventual consistency.

---

## Granule (гранула) и index_granularity

Данные внутри part логически разбиты на **гранулы** — пакеты строк фиксированного размера (по умолчанию **8192** строки, настраивается `index_granularity`).

```
Part
 ├── Granule 0  (8192 rows)
 ├── Granule 1  (8192 rows)
 └── Granule N  (остаток)
```

- Каждая гранула — минимальная единица, которую primary index и data-skipping indexes могут «отсечь» целиком.
- Меньше `index_granularity` → точнее отсев, но больше размер индекса и marks.
- `index_granularity_bytes` — альтернатива по объёму (в новых версиях).

**SensorGrid:** point query по `device_id` + узкому окну `ts` выигрывает, если префикс `ORDER BY` совпадает с фильтром — отсекаются целые гранулы внутри part.

---

## Sparse primary index (разреженный первичный индекс)

**Primary Key** в MergeTree — **не уникальный B-tree**, как в OLTP (Online Transaction Processing, транзакционная обработка). Это **разреженный индекс**: для каждой гранулы хранится одно значение ключа — обычно **минимум** первой строки гранулы по столбцам `PRIMARY KEY`.

Алгоритм чтения:

1. **Partition pruning** — отсечь целые партиции по выражению `PARTITION BY`.
2. По **primary.idx** — бинарный поиск гранул, чьи ключи могут пересекаться с условием `WHERE` по префиксу ключа.
3. По **marks** — перейти к нужным смещениям в `.bin` и прочитать только выбранные гранулы.

Правило селективности: фильтр должен **начинаться с префикса** `PRIMARY KEY` / `ORDER BY`. Если первый столбец ключа не в `WHERE` — индекс почти бесполезен (типичная ошибка на собеседовании).

```sql
-- TransitPulse: ключ (city_id, started_at, trip_id)
-- Хорошо: city_id + диапазон started_at
-- Плохо: только trip_id без city_id
```

См. также [indexes.md](./indexes.md), [partitioning-and-keys.md](./partitioning-and-keys.md).

---

## Marks (метки в колонках)

**Marks** — файлы с метаданными смещений для каждой гранулы в сжатом столбце (`.mrk` / `.mrk2`). По mark вычисляют, с какого байта в `.bin` читать блок следующей гранулы.

Без marks невозможно произвольное чтение колонки внутри part — пришлось бы сканировать файл с начала.

---

## Сжатие и codecs (кодеки)

Значения колонок сжимаются **блоками** с выбранным **codec** (кодеком сжатия). Базовый default — **LZ4** (быстрый, умеренная степень сжатия).

### Общие кодеки

| Codec | Назначение | PolyLake |
|-------|------------|----------|
| **LZ4** / **LZ4HC** | default, низкая latency чтения | большинство строковых/смешанных колонок |
| **ZSTD(level)** | лучше сжатие, выше CPU | cold tier SensorGrid, архивы |
| **NONE** | без сжатия | отладка, уже сжатые blob |

### Специализированные (числа, время)

| Codec | Идея | Кейс |
|-------|------|------|
| **Delta** | разность соседних | монотонные ID, счётчики |
| **DoubleDelta** | дельта от дельты | равномерные timestamp |
| **Gorilla** | для float временных рядов | метрики датчиков |
| **T64** | bit-packing целых | узкие UInt с малым диапазоном |

Пример для телеметрии:

```sql
CREATE TABLE polylake.sg_samples
(
    device_id UInt64,
    ts DateTime64(3) CODEC(DoubleDelta, ZSTD(3)),
    temp Float32 CODEC(Gorilla, ZSTD(1)),
    battery UInt8 CODEC(T64, LZ4)
)
ENGINE = MergeTree
ORDER BY (device_id, ts);
```

**Delta / DoubleDelta** хорошо работают, когда значения плавно растут (time series). **Gorilla** — для метрик с небольшими изменениями float. **T64** — когда после Delta остаётся узкий диапазон целых.

Порядок в `CODEC(A, B)` — сначала трансформация (Delta/…), потом общее сжатие (ZSTD/LZ4).

Проверка размеров:

```sql
SELECT column, type, sum(column_data_compressed_bytes), sum(column_data_uncompressed_bytes)
FROM system.parts_columns
WHERE database = 'polylake' AND table = 'sg_samples' AND active
GROUP BY column, type;
```

---

## Связка: INSERT → part → merge → чтение

```mermaid
flowchart LR
  INSERT[INSERT batch] --> PartN[New part]
  PartN --> BG[Background merge]
  BG --> PartL[Larger part sorted by ORDER BY]
  PartL --> Q[SELECT with PK prefix]
  Q --> G[Granule skip]
  G --> Read[Read column bins]
```

---

## Вопросы на собеседовании

1. Чем part отличается от партиции (partition)?
2. Почему 10 000 мелких INSERT хуже одного батча?
3. Что хранит sparse primary index — каждую строку или гранулу?
4. Можно ли по primary key сделать точечный lookup по UUID без префикса ORDER BY?
5. Зачем marks, если есть primary index?
6. Когда DoubleDelta лучше LZ4 на DateTime?
7. Влияет ли codec на результат `sum()` — нет, но на что влияет?
8. Где смотреть очередь merges и «застрявшие» parts?
9. Почему Replacing «не сработал» сразу после INSERT?
10. Как в TransitPulse оценить, что ingest создаёт too many parts?

## Связанные материалы

- [mergetree-family.md](./mergetree-family.md)
- [indexes.md](./indexes.md)
- [inserts.md](./inserts.md)
- SQL: [`01_mergetree_basics.sql`](../../clickhouse/sql/01_mergetree_basics.sql), [`13_system_tables_playbook.sql`](../../clickhouse/sql/13_system_tables_playbook.sql)