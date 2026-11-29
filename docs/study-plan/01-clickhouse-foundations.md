# Фаза 01 — ClickHouse: фундамент (архитектура, MergeTree, типы, ключи)

## Цель фазы

Объяснить «физику» **ClickHouse** (колоночная СУБД для OLAP): **parts** (парты — неизменяемые куски данных на диске), **merges** (слияния — фоновое склеивание партиций), **granules** (гранулы — блоки строк внутри парта), sparse index (разрежённый индекс); создать первую таблицу **MergeTree** (базовый движок хранения с сортировкой и партициями); выбрать типы данных и ключи так, чтобы запросы читали мало данных.

## Почему эта фаза сейчас

Всё остальное в CH (TTL, MV, Kafka, репликация) опирается на модель **part → merge → granule**. Без MergeTree и понимания PRIMARY KEY vs `ORDER BY` ответы на собеседовании рассыпаются. Iceberg и K8s пока не нужны — лаборатории идут против Compose из фазы 00.

---

## Чеклист тем

- [ ] Parts, merges, granules, marks, sparse primary index, codecs
- [ ] MergeTree: `PARTITION BY`, `ORDER BY`, `PRIMARY KEY`
- [ ] Типы: числовые, String/FixedString, LowCardinality, Enum, Array/Map/Nested, Nullable, Decimal, DateTime64, JSON
- [ ] Skipping indexes: minmax, set, bloom, ngrambf, tokenbf
- [ ] Базовый INSERT и чтение `system.parts`
- [ ] Связь с доменами: какие ключи для поездок / заказов / телеметрии

---

## Точные файлы

### Документация

| Путь | Тема |
|------|------|
| [`docs/clickhouse/README.md`](../clickhouse/README.md) | Индекс курса CH |
| [`docs/clickhouse/architecture.md`](../clickhouse/architecture.md) | Parts, merges, granules, codecs |
| [`docs/clickhouse/data-types.md`](../clickhouse/data-types.md) | Типы данных |
| [`docs/clickhouse/indexes.md`](../clickhouse/indexes.md) | PK vs ORDER BY, skipping indexes |
| [`docs/clickhouse/partitioning-and-keys.md`](../clickhouse/partitioning-and-keys.md) | Партиции и ключи сортировки |
| [`docs/clickhouse/mergetree-family.md`](../clickhouse/mergetree-family.md) | Раздел про базовый MergeTree (остальное — фаза 03) |
| [`clickhouse/README.md`](../../clickhouse/README.md) | Как монтируются конфиги |

### SQL-демо

| Путь | Что запускать |
|------|---------------|
| [`clickhouse/sql/01_mergetree_basics.sql`](../../clickhouse/sql/01_mergetree_basics.sql) | MergeTree + PARTITION/ORDER BY |
| [`clickhouse/sql/18_data_types_demo.sql`](../../clickhouse/sql/18_data_types_demo.sql) | Типы в контексте PolyLake |
| [`clickhouse/sql/19_skipping_indexes.sql`](../../clickhouse/sql/19_skipping_indexes.sql) | minmax, bloom, ngrambf |
| [`clickhouse/sql/13_system_tables_playbook.sql`](../../clickhouse/sql/13_system_tables_playbook.sql) | Начало: `system.parts` (полный playbook — фаза 04) |

### Контекст доменов

| Путь | Фокус |
|------|-------|
| [`docs/domains/transitpulse.md`](../domains/transitpulse.md) | Типичные измерения поездки |
| [`docs/domains/marketpulse.md`](../domains/marketpulse.md) | SKU / order_id |
| [`docs/domains/sensorgrid.md`](../domains/sensorgrid.md) | device_id, timestamp |

---

## Hands-on (практика)

### Упражнение A — Теория архитектуры

1. Прочитай `architecture.md` целиком.
2. **Нарисуй** цепочку: insert → part → merge → granule → mark → sparse index.
3. **Ответь:** зачем батчить INSERT? что будет при миллионе мелких inserts?

### Упражнение B — MergeTree basics

```powershell
docker exec -i polylake-clickhouse clickhouse-client --multiquery < clickhouse\sql\01_mergetree_basics.sql
```

1. **Наблюдай:** какие `PARTITION BY` / `ORDER BY` в скрипте.
2. После вставки запроси:
   ```sql
   SELECT partition, name, rows, bytes_on_disk
   FROM system.parts
   WHERE active AND database = currentDatabase()
   ORDER BY modification_time DESC
   LIMIT 20;
   ```
3. **Ответь:** совпадает ли PRIMARY KEY с префиксом ORDER BY? когда их разводят?

### Упражнение C — Типы данных

Запусти `18_data_types_demo.sql`.

1. Найди примеры **LowCardinality** (словарь для низкокардинальных строк) и **Array**.
2. **Ответь:** когда LowCardinality вреден? чем Nullable бьёт по производительности?

### Упражнение D — Skipping indexes

Запусти `19_skipping_indexes.sql`.

1. Сравни `EXPLAIN indexes = 1` до/после фильтра по колонкам с индексом (как в статье `indexes.md`).
2. **Ответь:** bloom vs minmax — когда какой для MarketPulse `sku_id` vs SensorGrid `device_id`?

### Упражнение E — Спроектируй DDL (на бумаге)

Для одной таблицы на домен запиши кандидатный `ORDER BY` и `PARTITION BY`:

| Домен | Таблица (логически) | PARTITION BY | ORDER BY |
|-------|---------------------|--------------|----------|
| TransitPulse | trips | ? | ? |
| MarketPulse | orders | ? | ? |
| SensorGrid | telemetry | ? | ? |

Сверь интуицию с `partitioning-and-keys.md` и доменами.

---

## Продуктовые сценарии

| Домен | Сценарий фазы |
|-------|---------------|
| **TransitPulse** | Поездки: партиция по дню/месяцу `event_time`, сортировка `(city_id, trip_id, event_time)` — быстрые срезы по городу |
| **MarketPulse** | Заказы: фильтр по `sku_id` → кандидат на bloom / LowCardinality для статуса |
| **SensorGrid** | Телеметрия: `(device_id, ts)` в ORDER BY; Array измерений — см. типы в `18` |

---

## Self-check / вопросы к интервью

1. Чем PRIMARY KEY в ClickHouse отличается от PK в PostgreSQL?
2. Что такое granule и как `index_granularity` влияет на чтение?
3. LZ4 vs ZSTD vs DoubleDelta/Gorilla — когда что?
4. Можно ли изменить ORDER BY без пересоздания таблицы? (ожидание: практически нет / через новую таблицу)
5. Почему «лишняя» колонка в начале ORDER BY убивает селективность фильтра?
6. Skipping index всегда ускоряет запрос? контрпример?

---

## Exit criteria

- [ ] Объясняешь parts/merges/granules без шпаргалки 2+ минуты
- [ ] Прогнал `01`, `18`, `19` на локальном CH
- [ ] Чётко разделяешь PARTITION BY (управление данными) и ORDER BY (локальность чтения)
- [ ] Назвал 5+ типов с мотивацией «зачем в PolyLake»
- [ ] Есть черновик DDL ключей для трёх доменов

**Следующая фаза:** [`02-clickhouse-ttl-partitions-mutations.md`](02-clickhouse-ttl-partitions-mutations.md) — опирается на MergeTree и `system.parts`.
