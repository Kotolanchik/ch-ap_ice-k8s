# Lakehouse — PolyLake

Холодный / исторический слой: **Apache Iceberg на MinIO**, каталог, Spark/Trino stubs и SQL-демо по трём доменам.

Статус фазы 2: **stubs + docs** — REST catalog / Spark jobs ещё не полностью заведены в Compose; артефакты готовы для разбора и доработки.

---

## Структура

```
lakehouse/
├── catalogs/
│   └── rest-catalog.env.example   # ENV: catalog URI + MinIO S3
├── sql/iceberg/                   # DDL и демо Iceberg SQL
│   ├── 01_create_transitpulse.sql
│   ├── 02_create_marketpulse.sql
│   ├── 03_create_sensorgrid.sql
│   ├── 04_schema_evolution_demo.sql
│   └── 05_time_travel_demo.sql
├── spark/jobs/
│   ├── ingest_transitpulse.py     # stub: seeds → Iceberg
│   └── compact_sensorgrid.py      # stub: compaction
└── trino/catalog/
    └── iceberg.properties         # Trino Iceberg REST connector
```

| Путь | Зачем |
|------|--------|
| `catalogs/` | Шаблон переменных REST catalog + warehouse `s3://warehouse/` |
| `sql/iceberg/` | CREATE TABLE / schema evolution / time travel (Spark/Trino SQL) |
| `spark/jobs/` | Заготовки ingest и compact (пока print-stubs) |
| `trino/catalog/` | Конфиг connector → REST catalog + MinIO |

Warehouse bucket в MinIO: `warehouse` (см. Compose).

---

## Как использовать

1. Поднять infra: `scripts/bootstrap.*` (MinIO + ClickHouse + Redpanda).
2. Скопировать/адаптировать `catalogs/rest-catalog.env.example` под локальный catalog (когда подключён).
3. DDL — из Spark SQL или Trino против Iceberg catalog:

```sql
-- пример: lakehouse/sql/iceberg/01_create_transitpulse.sql
CREATE TABLE IF NOT EXISTS transitpulse.trips (...)
USING iceberg
PARTITIONED BY (days(started_at), route_id);
```

4. Spark stubs (из корня репо):

```bash
python lakehouse/spark/jobs/ingest_transitpulse.py
python lakehouse/spark/jobs/compact_sensorgrid.py
```

5. Trino: смонтировать `trino/catalog/iceberg.properties` в каталог connector'ов Trino.

Чтение Iceberg из ClickHouse: `iceberg()` / Iceberg engine — см. docs ниже.

---

## Домены

| Домен | Iceberg-таблицы (типично) | Артефакты |
|-------|---------------------------|-----------|
| **TransitPulse** | `trips`, GPS, fare adjustments | `01_create_*`, `ingest_transitpulse.py`, time travel |
| **MarketPulse** | `orders`, catalog, clicks | `02_create_*`, schema evolution |
| **SensorGrid** | `telemetry`, devices, alerts | `03_create_*`, `compact_sensorgrid.py` |

Горячий путь — ClickHouse (`clickhouse/sql/`); озеро — история, schema evolution, compaction.

---

## Документация

- Индекс Iceberg: [`docs/iceberg/README.md`](../docs/iceberg/README.md)
- Catalog / Spark / Trino: [`docs/iceberg/catalog.md`](../docs/iceberg/catalog.md), [`spark-integration.md`](../docs/iceberg/spark-integration.md), [`trino-integration.md`](../docs/iceberg/trino-integration.md)
- ClickHouse ↔ Iceberg: [`docs/iceberg/clickhouse-iceberg.md`](../docs/iceberg/clickhouse-iceberg.md), [`docs/clickhouse/iceberg-read.md`](../docs/clickhouse/iceberg-read.md)
- Data flow: [`docs/architecture/data-flow.md`](../docs/architecture/data-flow.md)
- K8s (jobs/CronJobs): [`docs/kubernetes/README.md`](../docs/kubernetes/README.md)
- Карта репо: [`docs/PROJECT_MAP.md`](../docs/PROJECT_MAP.md)
