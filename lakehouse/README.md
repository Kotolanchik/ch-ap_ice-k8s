# Lakehouse — PolyLake

Холодный / исторический слой: **Apache Iceberg на MinIO**, **REST catalog**, Spark/Trino stubs и SQL-демо по **TransitPulse**, **MarketPulse**, **SensorGrid**.

Статус: **stubs + docs** — REST catalog / Spark jobs могут быть не полностью заведены в Compose; артефакты готовы для курса и доработки.

---

## Структура

```
lakehouse/
├── catalogs/
│   └── rest-catalog.env.example
├── sql/iceberg/                   # DDL + демо 01–12
├── spark/jobs/
│   ├── ingest_transitpulse.py
│   ├── compact_sensorgrid.py
│   └── expire_transitpulse_snapshots.py
└── trino/catalog/
    └── iceberg.properties
```

---

## SQL-плейлист (`sql/iceberg/`)

| # | Файл | Тема |
|---|------|------|
| 01 | `01_create_transitpulse.sql` | DDL TransitPulse |
| 02 | `02_create_marketpulse.sql` | DDL MarketPulse |
| 03 | `03_create_sensorgrid.sql` | DDL SensorGrid |
| 04 | `04_schema_evolution_demo.sql` | schema evolution |
| 05 | `05_time_travel_demo.sql` | snapshots / AS OF |
| 06 | `06_partitioning_evolution.sql` | partition evolution |
| 07 | `07_cow_mor_updates.sql` | CoW / MoR / MERGE |
| 08 | `08_branching_tagging.sql` | branches / tags |
| 09 | `09_maintenance.sql` | rewrite / expire / orphans |
| 10 | `10_clustering_zorder.sql` | sort / Z-order |
| 11 | `11_metadata_tables.sql` | `.snapshots`, `.files`, … |
| 12 | `12_acid_concurrency_notes.sql` | ACID / concurrency |

Полная матрица: [`docs/iceberg/README.md`](../docs/iceberg/README.md).

---

## Как использовать

1. Infra: `scripts/bootstrap.*` (MinIO, ClickHouse, Redpanda).
2. ENV: скопируйте `catalogs/rest-catalog.env.example` → `rest-catalog.env` (не коммитьте секреты).
3. Выполните SQL в Spark SQL / Trino с catalog `polylake` (см. [`docs/iceberg/first-table.md`](../docs/iceberg/first-table.md)).
4. Spark stubs (без кластера — проверка каркаса):

```bash
python lakehouse/spark/jobs/ingest_transitpulse.py
python lakehouse/spark/jobs/compact_sensorgrid.py
python lakehouse/spark/jobs/expire_transitpulse_snapshots.py
```

5. С PySpark + Iceberg runtime — раскомментируйте `build_spark()` в job; `spark-submit` с packages `iceberg-spark-runtime` и env из `rest-catalog.env`.

6. Trino: смонтируйте `trino/catalog/iceberg.properties`.

Чтение lake из ClickHouse: [`docs/iceberg/clickhouse-iceberg.md`](../docs/iceberg/clickhouse-iceberg.md).

---

## Домены

| Домен | Таблицы | Артефакты |
|-------|---------|-----------|
| **TransitPulse** | trips, gps, corrections | `01`, `05`, `07`, `ingest_*`, `expire_*` |
| **MarketPulse** | orders, catalog, clicks | `02`, `04`, `07`, `10` |
| **SensorGrid** | telemetry | `03`, `06`, `09`, `compact_*` |

Горячий путь — ClickHouse (`clickhouse/sql/`); Iceberg — история, evolution, compliance.

---

## Документация

- Индекс и матрица: [`docs/iceberg/README.md`](../docs/iceberg/README.md)
- Архитектура metadata: [`docs/iceberg/architecture.md`](../docs/iceberg/architecture.md)
- ACID: [`docs/iceberg/acid-transactions.md`](../docs/iceberg/acid-transactions.md)
- K8s jobs: [`docs/kubernetes/README.md`](../docs/kubernetes/README.md)