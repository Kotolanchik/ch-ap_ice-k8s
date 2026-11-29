# Apache Iceberg в PolyLake — индекс курса (SubQuery-style)

**Apache Iceberg** — открытый **table format** (формат таблицы озера: метаданные, **snapshot** (снимки), эволюция схемы отдельно от файлов данных). Карта тем по мотивам Iceberg Fundamentals, привязанная к доменам PolyLake:

| Домен | Продукт | Типичные таблицы Iceberg |
|-------|---------|--------------------------|
| Мобильность | **TransitPulse** | `trips`, `gps_points`, `fare_adjustments`, `trip_corrections` |
| Маркетплейс | **MarketPulse** | `orders`, `order_items`, `product_catalog`, `clicks`, `returns` |
| IoT | **SensorGrid** | `telemetry`, `device_registry`, `alerts`, `calibration_events` |

Стек PolyLake: **MinIO (S3)** → **Iceberg REST Catalog** (**catalog** — каталог метаданных таблиц по HTTP) → writers (**Spark**) / readers (**Trino**, **ClickHouse**) → **Kubernetes (kind)**.

**Сначала mental model:** [`docs/architecture/iceberg-internals.md`](../architecture/iceberg-internals.md).

---

## Матрица покрытия тем

| # | Тема курса | Документ | SQL / job | Статус |
|---|------------|----------|-----------|--------|
| 1 | Зачем Iceberg, vs Hive/Delta/Hudi | [overview.md](./overview.md) | `01–03` | ✅ |
| 2 | Архитектура metadata | [architecture.md](./architecture.md) | `11` | ✅ |
| 3 | ACID, optimistic concurrency | [acid-transactions.md](./acid-transactions.md) | `12` | ✅ |
| 4 | Catalogs: REST, HMS, Glue, Nessie | [catalog.md](./catalog.md) | — | ✅ |
| 5 | Первая таблица (REST + MinIO) | [first-table.md](./first-table.md) | `01` | ✅ |
| 6 | Schema evolution | [schema-evolution.md](./schema-evolution.md) | `04` | ✅ |
| 7 | Hidden partitioning, evolution | [partition-evolution.md](./partition-evolution.md) | `06` | ✅ |
| 8 | Snapshots, time travel | [time-travel.md](./time-travel.md) | `05` | ✅ |
| 9 | Metadata tables | [metadata-tables.md](./metadata-tables.md) | `11` | ✅ |
| 10 | CoW vs MoR, deletes | [row-level-updates.md](./row-level-updates.md) | `07` | ✅ |
| 11 | Compaction и maintenance (обслуживание — регулярные работы по компактации и очистке) | [compaction-and-maintenance.md](./compaction-and-maintenance.md) | `09` | ✅ |
| 12 | Clustering / Z-order | [clustering-zorder.md](./clustering-zorder.md) | `10` | ✅ |
| 13 | Branches & tags | [branching-tagging.md](./branching-tagging.md) | `08` | ✅ |
| 14 | Concurrency (кратко) | [concurrency-and-isolation.md](./concurrency-and-isolation.md) | `12` | ✅ |
| 15 | Spark | [spark-integration.md](./spark-integration.md) | jobs | ✅ |
| 16 | Trino | [trino-integration.md](./trino-integration.md) | trino catalog | ✅ |
| 17 | ClickHouse ↔ Iceberg | [clickhouse-iceberg.md](./clickhouse-iceberg.md) | CH docs | ✅ |
| 18 | File formats | [file-formats.md](./file-formats.md) | DDL | ✅ |
| 19 | Use cases по доменам | [use-cases-by-domain.md](./use-cases-by-domain.md) | — | ✅ |

---

## Все документы

**Фундамент:** [overview](./overview.md) · [architecture](./architecture.md) · [acid-transactions](./acid-transactions.md) · [first-table](./first-table.md)

**Каталог и метаданные:** [catalog](./catalog.md) · [metadata-tables](./metadata-tables.md) · [schema-evolution](./schema-evolution.md) · [partition-evolution](./partition-evolution.md)

**Версии и layout:** [time-travel](./time-travel.md) · [branching-tagging](./branching-tagging.md) · [clustering-zorder](./clustering-zorder.md) · [file-formats](./file-formats.md)

**Запись и эксплуатация:** [row-level-updates](./row-level-updates.md) · [compaction-and-maintenance](./compaction-and-maintenance.md) · [concurrency-and-isolation](./concurrency-and-isolation.md)

**Движки:** [spark-integration](./spark-integration.md) · [trino-integration](./trino-integration.md) · [clickhouse-iceberg](./clickhouse-iceberg.md) · [use-cases-by-domain](./use-cases-by-domain.md)

---

## SQL-плейлист (`lakehouse/sql/iceberg/`)

| Файл | Содержание |
|------|------------|
| `01_create_transitpulse.sql` | DDL TransitPulse |
| `02_create_marketpulse.sql` | DDL MarketPulse |
| `03_create_sensorgrid.sql` | DDL SensorGrid |
| `04_schema_evolution_demo.sql` | ADD/RENAME |
| `05_time_travel_demo.sql` | AS OF / snapshots |
| `06_partitioning_evolution.sql` | SET PARTITION SPEC |
| `07_cow_mor_updates.sql` | MERGE, DELETE, MoR/CoW |
| `08_branching_tagging.sql` | branches, tags |
| `09_maintenance.sql` | rewrite, expire |
| `10_clustering_zorder.sql` | sort, zorder |
| `11_metadata_tables.sql` | `.snapshots`, `.files`, … |
| `12_acid_concurrency_notes.sql` | ACID patterns |

---

## Артефакты репозитория

| Путь | Назначение |
|------|------------|
| `lakehouse/catalogs/rest-catalog.env.example` | ENV REST catalog + MinIO |
| `lakehouse/sql/iceberg/01–12` | DDL и демо SQL |
| `lakehouse/spark/jobs/ingest_transitpulse.py` | stub (заглушка) ingest |
| `lakehouse/spark/jobs/compact_sensorgrid.py` | stub (заглушка) compaction + expire (telemetry) |
| `lakehouse/spark/jobs/expire_transitpulse_snapshots.py` | stub (заглушка) expire (trips) |
| `lakehouse/trino/catalog/iceberg.properties` | Trino connector |
| `k8s/*` | [../kubernetes/](../kubernetes/) |

---

## Чеклист собеседования

1. **Table format** vs **file format**; иерархия metadata ([architecture](./architecture.md)).
2. REST vs HMS vs Glue ([catalog](./catalog.md)).
3. **Optimistic commit** (оптимистичный commit) + **snapshot isolation** ([acid-transactions](./acid-transactions.md)).
4. **Hidden partitioning** + evolution (`06`).
5. **Time travel** + metadata tables (`05`, `11`).
6. **CoW** vs **MoR** (`07`).
7. maintenance (обслуживание — регулярные работы по компактации и очистке) — `09`, spark jobs.
8. Lake (Iceberg, cold path — холодный путь) vs hot OLAP (ClickHouse, hot path — горячий путь).

---

## Рекомендуемый порядок чтения

`overview` → `architecture` → `first-table` → `catalog` → `acid-transactions` → `schema-evolution` → `partition-evolution` → `time-travel` → `metadata-tables` → `row-level-updates` → `clustering-zorder` → `compaction-and-maintenance` → `branching-tagging` → integrations → `use-cases-by-domain`.