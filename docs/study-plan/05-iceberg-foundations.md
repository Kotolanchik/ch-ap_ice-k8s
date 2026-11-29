# Фаза 05 — Iceberg: фундамент (зачем, архитектура, **catalog** (каталог метаданных), первая таблица)

## Цель фазы

Понять **Apache Iceberg** как **table format** (формат таблицы озера: метаданные и снимки отдельно от файлов данных Parquet/ORC), иерархию metadata, роль **catalog** (каталог — реестр таблиц и указатель на текущий metadata), создать ментальную модель DDL трёх доменов на MinIO.

## Почему эта фаза сейчас

Ты уже знаешь **hot path** (горячий путь — OLAP в CH; фазы 01–04) и мост `iceberg-read`. Теперь — **cold path** (холодный путь — долгое озеро на MinIO). Архитектура **metadata** (метаданные — цепочка JSON и manifest-файлов) и **catalog** (каталог — реестр имён таблиц) **обязательны до** **time travel** (путешествие во времени по снимкам), CoW/MoR и **maintenance** (обслуживание — compact и expire): иначе «AS OF **snapshot** (снимок — версия таблицы)» звучит магией. Полный Spark в v1 может быть **stub** (заглушка — каркас без живого кластера) (🟡) — учим по SQL/докам репо и проговариваем запуск.

---

## Чеклист тем

- [ ] Table format vs file format; Iceberg vs Hive tables / Delta / Hudi (обзорно)
- [ ] Metadata layers: table metadata → manifest list → **manifest** (манифест — список data-файлов в срезе) → data files
- [ ] **Snapshot** (снимок), snapshot isolation (вводно)
- [ ] Catalogs: REST, HMS, Glue, Nessie — что выбирает PolyLake
- [ ] Первая таблица: REST + MinIO **warehouse** (корневой префикс таблиц в object storage)
- [ ] DDL доменов TransitPulse / MarketPulse / SensorGrid
- [ ] File formats (Parquet и сжатие) — обзор
- [ ] ACID optimistic concurrency (вводно; детали — фаза 06/07)

---

## Точные файлы

### Документация

| Путь | Тема |
|------|------|
| [`docs/iceberg/README.md`](../iceberg/README.md) | Индекс курса |
| [`docs/iceberg/overview.md`](../iceberg/overview.md) | Зачем Iceberg |
| [`docs/iceberg/architecture.md`](../iceberg/architecture.md) | Metadata chain |
| [`docs/iceberg/catalog.md`](../iceberg/catalog.md) | Типы catalog |
| [`docs/iceberg/first-table.md`](../iceberg/first-table.md) | Первая таблица |
| [`docs/iceberg/acid-transactions.md`](../iceberg/acid-transactions.md) | ACID / commit |
| [`docs/iceberg/file-formats.md`](../iceberg/file-formats.md) | Parquet и др. |
| [`docs/iceberg/use-cases-by-domain.md`](../iceberg/use-cases-by-domain.md) | Доменные кейсы |
| [`lakehouse/README.md`](../../lakehouse/README.md) | Слой озера в репо |

### SQL и конфиги

| Путь | Тема |
|------|------|
| [`lakehouse/sql/iceberg/01_create_transitpulse.sql`](../../lakehouse/sql/iceberg/01_create_transitpulse.sql) | DDL TransitPulse |
| [`lakehouse/sql/iceberg/02_create_marketpulse.sql`](../../lakehouse/sql/iceberg/02_create_marketpulse.sql) | DDL MarketPulse |
| [`lakehouse/sql/iceberg/03_create_sensorgrid.sql`](../../lakehouse/sql/iceberg/03_create_sensorgrid.sql) | DDL SensorGrid |
| [`lakehouse/sql/iceberg/11_metadata_tables.sql`](../../lakehouse/sql/iceberg/11_metadata_tables.sql) | Metadata tables (обзор; глубоко в 06) |
| [`lakehouse/sql/iceberg/12_acid_concurrency_notes.sql`](../../lakehouse/sql/iceberg/12_acid_concurrency_notes.sql) | Заметки ACID |
| [`lakehouse/catalogs/rest-catalog.env.example`](../../lakehouse/catalogs/rest-catalog.env.example) | ENV REST catalog |
| [`lakehouse/trino/catalog/iceberg.properties`](../../lakehouse/trino/catalog/iceberg.properties) | Trino connector (задел) |

---

## Hands-on (практика)

### Упражнение A — Metadata chain на бумаге

1. Прочитай `overview.md` + `architecture.md`.
2. Нарисуй: **catalog → metadata.json → manifest list → manifest → Parquet**.
3. **Ответь:** что меняется при append-only INSERT? что остаётся неизменным в data files?

### Упражнение B — Catalog PolyLake

1. `catalog.md` + `rest-catalog.env.example`.
2. Сопоставь переменные с бакетом `warehouse` на MinIO (фаза 00).
3. **Ответь:** зачем catalog, если путь к файлам и так в S3? REST vs Hive Metastore — плюс для локального стенда?

### Упражнение C — DDL трёх доменов

Прочитай (и по возможности выполни в Spark SQL / Trino, если стенд готов; иначе — dry-run глазами):

- `01_create_transitpulse.sql`
- `02_create_marketpulse.sql`
- `03_create_sensorgrid.sql`

Заполни:

| Домен | Ключевые таблицы | Partition hint в DDL | Зачем в озере, а не только в CH |
|-------|------------------|----------------------|--------------------------------|
| TransitPulse | | | |
| MarketPulse | | | |
| SensorGrid | | | |

Сверь с `use-cases-by-domain.md` и `first-table.md`.

### Упражнение D — ACID intro

1. `acid-transactions.md` + просмотр `12_acid_concurrency_notes.sql`.
2. **Ответь:** что такое optimistic concurrency control в Iceberg одним абзацем?
3. Не углубляйся в CoW/MoR — это фаза 06.

### Упражнение E — Сравнение с ClickHouse

Таблица на 5 строк: «фича → как в CH → как в Iceberg» (партиции, схема, time travel, upsert, TTL). Пока time travel пометь «фаза 06».

---

## Продуктовые сценарии

| Домен | Сценарий фазы |
|-------|---------------|
| **TransitPulse** | Долгоживущие `trips` / `gps_points` в warehouse для расследований |
| **MarketPulse** | `product_catalog` и история заказов как источник для сверки с CH-витриной |
| **SensorGrid** | Сырая телеметрия в Iceberg после истечения hot TTL в CH |

---

## Self-check / вопросы к интервью

1. Table format ≠ file format — объясни на примере Parquet + Iceberg.
2. Перечисли слои metadata сверху вниз.
3. Что хранит catalog?
4. Чем snapshot isolation помогает читателям во время записи?
5. Почему PolyLake держит и CH, и Iceberg, а не одно из двух?
6. Где в репо лежат DDL и REST ENV?

---

## Exit criteria

- [ ] Рисуешь metadata chain без подсказки
- [ ] Объясняешь роль REST catalog + MinIO в PolyLake
- [ ] Разобрал DDL `01`–`03` (выполнил или dry-run с пометками)
- [ ] Можешь за 3 минуты ответить «зачем Iceberg рядом с ClickHouse»
- [ ] Прочитал overview, architecture, catalog, first-table, acid (intro)

**Следующая фаза:** [`06-iceberg-mutations-partitions-time-travel-branches.md`](06-iceberg-mutations-partitions-time-travel-branches.md)
