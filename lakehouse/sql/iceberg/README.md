# SQL Iceberg — PolyLake

Учебные скрипты на диалекте **Spark SQL** + процедуры `CALL system.*` Iceberg (в т.ч. **maintenance** — компактация и expire). Не путать с ClickHouse SQL из `clickhouse/sql/` — синтаксис и каталог другие.

**Предусловия для реального запуска:** REST catalog, **warehouse** (корневой префикс озера в object storage) на MinIO, сессия Spark SQL или Trino с catalog `polylake` (или аналог). В Compose v1 compute/catalog **не** подняты — скрипты всё равно полезны для разбора на собесе и как чеклист **wiring** (обвязка — связка catalog, compute и S3).

---

## Плейлист

| Файл | Что делает | Docs |
|------|------------|------|
| `01_create_transitpulse.sql` | Namespace + trips/gps/…; format v2; MoR; Parquet+ZSTD; partition `days`+`bucket` | first-table, spark-integration |
| `02_create_marketpulse.sql` | Catalog/orders/clicks DDL | schema-evolution, row-level-updates |
| `03_create_sensorgrid.sql` | Telemetry + registry; комментарии про hours→days | partition-evolution, compaction |
| `04_schema_evolution_demo.sql` | ADD/RENAME/TYPE/DROP на `product_catalog` | schema-evolution |
| `05_time_travel_demo.sql` | `.snapshots`, AS OF, rollback (осторожно) | time-travel |
| `06_partitioning_evolution.sql` | Hidden filter + `SET PARTITION SPEC` | partition-evolution |
| `07_cow_mor_updates.sql` | Переключение CoW/MoR, MERGE corrections | row-level-updates |
| `08_branching_tagging.sql` | refs / branch / tag (часть команд в комментариях) | branching-tagging |
| `09_maintenance.sql` | binpack rewrite, expire, orphans | compaction-and-maintenance |
| `10_clustering_zorder.sql` | WRITE ORDERED BY, sort/zorder rewrite | clustering-zorder |
| `11_metadata_tables.sql` | `.files`, `.history`, … | metadata-tables |
| `12_acid_concurrency_notes.sql` | Два append, overwrite partition, read-your-writes | acid-transactions, concurrency |

Рекомендуемый порядок: `01`–`03` → `04`–`07` → `09`–`10` → `08` → `11`–`12`.

---

## Как выполнять (когда стенд готов)

```sql
-- Spark: USE / defaultCatalog = polylake
-- Затем по файлу:
-- spark-sql -f lakehouse/sql/iceberg/01_create_transitpulse.sql
```

В Trino синтаксис metadata tables / `CALL` может чуть отличаться — сверяйте [`docs/iceberg/trino-integration.md`](../../../docs/iceberg/trino-integration.md).

Индекс курса: [`docs/iceberg/README.md`](../../../docs/iceberg/README.md). Обзор lake: [`../../README.md`](../../README.md).
