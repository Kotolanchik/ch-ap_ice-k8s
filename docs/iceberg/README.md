# Apache Iceberg в PolyLake — индекс для собеседований

Карта тем в стиле курса SubQuery / Iceberg Fundamentals, привязанная к продуктовым доменам PolyLake:

| Домен | Продукт | Типичные таблицы Iceberg |
|-------|---------|--------------------------|
| Мобильность | **TransitPulse** | `trips`, `gps_points`, `fare_adjustments`, `trip_corrections` |
| Маркетплейс | **MarketPulse** | `orders`, `order_items`, `product_catalog`, `clicks`, `returns` |
| IoT | **SensorGrid** | `telemetry`, `device_registry`, `alerts`, `calibration_events` |

Стек PolyLake: **MinIO (S3)** → **Iceberg REST Catalog** → writers (**Spark**) / readers (**Trino**, **ClickHouse**) → оркестрация на **Kubernetes (kind)**.

---

## Темы курса → файлы

| # | Тема (SubQuery-style) | Документ | Продуктовый якорь |
|---|----------------------|----------|-------------------|
| 1 | Table format vs file format, vs Hive/Delta/Hudi | [overview.md](./overview.md) | Зачем lakehouse для всех трёх доменов |
| 2 | Catalogs: REST, HMS, Nessie, Glue | [catalog.md](./catalog.md) | Локальный REST + MinIO |
| 3 | Schema evolution | [schema-evolution.md](./schema-evolution.md) | MarketPulse: эволюция каталога товаров |
| 4 | Hidden partitioning & partition evolution | [partition-evolution.md](./partition-evolution.md) | SensorGrid: time bucketing |
| 5 | Snapshots, time travel, rollback | [time-travel.md](./time-travel.md) | TransitPulse: аудит правок поездок |
| 6 | Compaction & maintenance | [compaction-and-maintenance.md](./compaction-and-maintenance.md) | CronJob rewrite/expire |
| 7 | MoR vs CoW, deletes | [row-level-updates.md](./row-level-updates.md) | Коррекции, возвраты, калибровки |
| 8 | Branches & tags (Nessie-style) | [branching-tagging.md](./branching-tagging.md) | Эксперименты витрин |
| 9 | Spark SQL DDL/DML | [spark-integration.md](./spark-integration.md) | Ingest + compact jobs |
| 10 | Trino connector | [trino-integration.md](./trino-integration.md) | Ad-hoc аналитика |
| 11 | ClickHouse ↔ Iceberg | [clickhouse-iceberg.md](./clickhouse-iceberg.md) | Мост к `docs/clickhouse/iceberg-read.md` |
| 12 | Parquet / ORC / Avro | [file-formats.md](./file-formats.md) | Выбор формата по домену |
| 13 | Optimistic concurrency, isolation | [concurrency-and-isolation.md](./concurrency-and-isolation.md) | Параллельный ingest |
| 14 | Сценарии по доменам | [use-cases-by-domain.md](./use-cases-by-domain.md) | Глубокие продуктовые кейсы |

---

## Артефакты репозитория

| Путь | Назначение |
|------|------------|
| `lakehouse/catalogs/rest-catalog.env.example` | ENV для локального REST catalog + MinIO |
| `lakehouse/sql/iceberg/*.sql` | DDL/демо: create, schema evolution, time travel |
| `lakehouse/spark/jobs/ingest_transitpulse.py` | Stub Spark ingest TransitPulse |
| `lakehouse/spark/jobs/compact_sensorgrid.py` | Stub compaction SensorGrid |
| `lakehouse/trino/catalog/iceberg.properties` | Конфиг Trino Iceberg connector |
| `k8s/manifests/*`, `k8s/helm/polylake/` | Платформа запуска (см. [../kubernetes/](../kubernetes/)) |

---

## Как готовиться к собеседованию (чеклист)

1. Объяснить разницу **table format** / **file format** без путаницы с Parquet.
2. Нарисовать путь: `INSERT` → data files → manifest → snapshot → catalog pointer.
3. Показать schema evolution на примере MarketPulse (rename колонки без rewrite всех файлов).
4. Объяснить hidden partitioning на SensorGrid `event_ts` → `days(event_ts)`.
5. Сказать, когда CoW, когда MoR, и что такое position vs equality deletes.
6. Описать maintenance: rewrite → expire snapshots → remove orphan files.
7. Связать Iceberg с ClickHouse: lake = cold/history, CH = hot OLAP.
8. На K8s: кто пишет (Spark Job/CronJob), кто хранит метаданные (catalog), кто читает (Trino/CH).

---

## Рекомендуемый порядок чтения

`overview` → `catalog` → `schema-evolution` → `partition-evolution` → `time-travel` → `row-level-updates` → `compaction-and-maintenance` → `spark-integration` / `trino-integration` → `clickhouse-iceberg` → `use-cases-by-domain`.
