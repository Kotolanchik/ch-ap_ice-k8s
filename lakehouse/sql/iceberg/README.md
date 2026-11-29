# SQL Iceberg — PolyLake

Учебные скрипты на диалекте **Spark SQL** + процедуры `CALL system.*` Iceberg (в т.ч. **maintenance** — компактация и expire). Не путать с ClickHouse SQL из `clickhouse/sql/`.

**Стенд:** REST catalog + warehouse `s3://warehouse/` на MinIO + контейнер `polylake-spark` (Spark 3.5.1 + Iceberg 1.6.x packages).

---

## Плейлист

| Файл | Что делает | Docs |
|------|------------|------|
| `00_seed_demo.sql` | Минимальные INSERT после `01`–`03` | — |
| `01_create_transitpulse.sql` | Namespace + trips/gps/…; format v2; MoR; days+bucket | first-table, spark-integration |
| `02_create_marketpulse.sql` | Catalog/orders/clicks DDL | schema-evolution, row-level-updates |
| `03_create_sensorgrid.sql` | Telemetry + registry | partition-evolution, compaction |
| `04_schema_evolution_demo.sql` | ADD/RENAME/TYPE/DROP | schema-evolution |
| `05_time_travel_demo.sql` | `.snapshots`, AS OF | time-travel |
| `06_partitioning_evolution.sql` | Hidden filter + `ADD PARTITION FIELD` (Spark) | partition-evolution |
| `07_cow_mor_updates.sql` | CoW/MoR, MERGE, DELETE | row-level-updates |
| `08_branching_tagging.sql` | refs / branch / tag (часть в комментариях) | branching-tagging |
| `09_maintenance.sql` | binpack rewrite, expire | compaction-and-maintenance |
| `10_clustering_zorder.sql` | WRITE ORDERED BY, sort rewrite | clustering-zorder |
| `11_metadata_tables.sql` | `.files`, `.history`, `.manifests` | metadata-tables |
| `12_acid_concurrency_notes.sql` | append, overwrite partition | acid-transactions |
| `13_mor_rewrite_for_ch.sql` | rewrite после MoR → читаемый CH `iceberg()` | [iceberg-read.md](../../../docs/clickhouse/iceberg-read.md) |

Порядок: `01`–`03` → `00_seed` → `04`–`12`; `13` — после `07`, если нужен CH read trips.

---

## Как выполнять

```powershell
# весь плейлист
.\scripts\run-iceberg-sql.ps1

# один файл
docker exec polylake-spark bash /opt/polylake/spark/bin/run-spark-sql.sh `
  /opt/polylake/sql/iceberg/01_create_transitpulse.sql
```

Проверка через Trino:

```powershell
docker exec polylake-trino trino --execute "SELECT count(*) FROM iceberg.transitpulse.trips"
```

Индекс курса: [`docs/iceberg/README.md`](../../../docs/iceberg/README.md).
