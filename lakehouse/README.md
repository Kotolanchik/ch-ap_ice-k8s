# Lakehouse — PolyLake

**Lakehouse** здесь — холодный / исторический слой: таблицы **Apache Iceberg** (открытый табличный формат озера данных: метаданные, снимки, эволюция схемы отдельно от файлов) поверх **MinIO** (S3-совместимое объектное хранилище), плюс конфиг **REST catalog** (сервис каталога таблиц по HTTP), заготовки jobs на **Apache Spark** (движок распределённой обработки) и коннектор **Trino** (SQL-движок federated-запросов).

Горячий OLAP остаётся в [`clickhouse/`](../clickhouse/README.md). Iceberg — история, **time travel** (чтение данных на момент в прошлом), schema/partition evolution, ACID-снимки, **compaction** (компактация — объединение мелких файлов).

**Статус (честно):**

| Артефакт | Состояние |
|----------|-----------|
| `sql/iceberg/01`–`12` | Учебный SQL (диалект Spark SQL / процедуры Iceberg); нужен catalog + compute |
| `catalogs/rest-catalog.env.example` | Шаблон ENV; **REST catalog в Compose v1 не поднят** (есть только бакет MinIO `warehouse`) |
| `spark/jobs/*.py` | **Stubs** (заглушки): печатают план и выходят 0; `build_spark()` → `NotImplementedError` |
| `trino/catalog/iceberg.properties` | Пример свойств каталога Trino; сервиса Trino в Compose **нет** |
| Docs в `docs/iceberg/` | Полный курс — основной способ «пройти тему» без полного lake-кластера |

---

## Глоссарий

| Термин | Что это |
|--------|---------|
| **Apache Iceberg** | **Table format** (формат таблицы): список файлов данных + snapshot + схема; движки читают один логический «табличный» API. |
| **table format vs file format** | Parquet/ORC — **file format** (как упакованы строки в файле); Iceberg — как набор файлов становится версионируемой таблицей. |
| **Parquet** | Колоночный файловый формат; в DDL PolyLake — `write.format.default = parquet`. |
| **MinIO** | Локальный S3: бакеты `warehouse` (Iceberg), `raw` (landing), `clickhouse-backups`. |
| **catalog** (каталог метаданных таблиц) | Реестр: namespace → таблица → указатель на metadata location. Без catalog движки не найдут таблицу. |
| **REST catalog** | Каталог Iceberg по HTTP API (удобно Spark/Trino/Flink с одним URI). |
| **warehouse** (склад данных — корневой префикс/бакет) | Корневой S3-префикс/бакет, где лежат metadata и data Iceberg. |
| **namespace** (пространство имён — логическая «БД») | Логическая «БД» в catalog (`transitpulse`, `marketpulse`, `sensorgrid`). |
| **snapshot** (снимок состояния таблицы) | Иммутабельная версия таблицы после commit. |
| **time travel** (чтение на момент в прошлом) | `TIMESTAMP AS OF` / `VERSION AS OF` — читать старый snapshot. |
| **CoW** (Copy-on-Write — копия при записи) | Обновление переписывает data-файлы целиком (проще читать, дороже писать). |
| **MoR** (Merge-on-Read — слияние при чтении) | Пишет delete/update files; читатель мержит на лету (дешевле частые правки, пока не сжать). |
| **compaction** / rewrite (компактация) | Перепись мелких файлов в крупные (`rewrite_data_files`) — критично для IoT. |
| **orphan files** (файлы-сироты без ссылок в метаданных) | Файлы в warehouse без ссылки из metadata (после aborted commit). |
| **Spark** | Типичный **writer** lake: batch/stream → Iceberg; процедуры **maintenance** (обслуживание — компактация и очистка). |
| **Trino** | Типичный **интерактивный reader** SQL ad-hoc / BI поверх того же catalog. |
| **ClickHouse** | Опциональный reader (`iceberg()` / engine) для сверки с hot-витринами. |

Домены: **TransitPulse** (мобильность), **MarketPulse** (маркетплейс), **SensorGrid** (IoT).

---

## Структура

```
lakehouse/
├── README.md
├── catalogs/
│   ├── rest-catalog.env.example   # ENV: CATALOG_URI, WAREHOUSE, MinIO keys
│   └── README.md
├── sql/iceberg/                   # 01–12 DDL и демо
│   └── README.md
├── spark/jobs/
│   ├── ingest_transitpulse.py           # stub ingest
│   ├── compact_sensorgrid.py            # stub compaction + expire
│   ├── expire_transitpulse_snapshots.py # stub expire (длинный retention)
│   └── README.md
└── trino/
    ├── catalog/iceberg.properties
    └── README.md
```

| Путь | Зачем | Как |
|------|--------|-----|
| `catalogs/` | Один набор переменных для Spark/Trino/будущего REST-сервиса | Скопировать example → `rest-catalog.env` (не коммитить) |
| `sql/iceberg/` | Плейлист тем курса Iceberg на доменах PolyLake | Выполнять в Spark SQL / Trino при живом catalog |
| `spark/jobs/` | Каркас production-подобных job (ingest / compact / expire) | Сейчас stub; позже `spark-submit` + packages |
| `trino/catalog/` | Подключение Trino к тому же REST + MinIO | Смонтировать в `etc/catalog/` контейнера Trino |

---

## Поток данных (целевой)

```
Генераторы / Redpanda / landing (MinIO raw)
              │
              ▼
     Spark jobs (writer)  ──append / MERGE / overwritePartitions──►  Iceberg tables
              │                                                         │
              │                                            metadata + Parquet в
              │                                            s3://…warehouse/ (MinIO)
              ▼                                                         │
     REST Catalog (имена, pointers) ◄───────────────────────────────────┘
              │
      ┌───────┼───────────────────┐
      ▼       ▼                   ▼
   Trino   Spark SQL         ClickHouse (опционально)
   ad-hoc  batch/отчет       iceberg() / Iceberg engine
                              сверка с hot MergeTree
```

**Почему REST catalog:** один URI для разных движков; проще локально и в K8s, чем поднимать Hive Metastore. Glue/Nessie — альтернативы в [`docs/iceberg/catalog.md`](../docs/iceberg/catalog.md).

**Почему Spark vs Trino:**

| Задача | Обычно |
|--------|--------|
| Ingest, MERGE, rewrite, expire, backfill | **Spark** |
| Интерактивный SQL, BI, «пощупать» metadata tables | **Trino** |
| Низкая задержка дашбордов / Kafka MV | **ClickHouse** (hot), не lake |

**Maintenance** (обслуживание — регулярные работы по компактации и очистке; SensorGrid tiny files, expire TransitPulse для аудита) — SQL `09` + stubs в `spark/jobs/`; в K8s задуманы **CronJob** (задание по расписанию) ([`docs/kubernetes/jobs-cronjobs.md`](../docs/kubernetes/jobs-cronjobs.md)).

---

## Как пользоваться сейчас (local-first v1)

Пошаговые команды по всему стенду (Compose, MinIO, Redpanda, stubs, kind): [`docs/operations/README.md`](../docs/operations/README.md).  
Роли Spark vs Trino vs ClickHouse: [`docs/operations/spark-vs-trino.md`](../docs/operations/spark-vs-trino.md).

1. **Infra:** `scripts/bootstrap.*` — поднимет MinIO (бакет `warehouse`), ClickHouse, Redpanda. **Не** поднимает Iceberg REST / Spark / Trino.
2. **Теория:** идите по [`docs/iceberg/README.md`](../docs/iceberg/README.md) (матрица тем 1–19).
3. **ENV:** см. [`catalogs/README.md`](catalogs/README.md) — скопируйте example, подставьте URI когда появится catalog.
4. **SQL:** читайте и разбирайте [`sql/iceberg/`](sql/iceberg/README.md); выполнять имеет смысл после появления Spark/Trino + REST.
5. **Stubs:** проверка каркаса без кластера:

```powershell
python lakehouse/spark/jobs/ingest_transitpulse.py
python lakehouse/spark/jobs/compact_sensorgrid.py
python lakehouse/spark/jobs/expire_transitpulse_snapshots.py
# ожидайте OK (stub exit): NotImplementedError …
```

6. **Когда будет PySpark + Iceberg runtime** (идея):

```bash
# пример; версии пакетов сверяйте с docs/iceberg/spark-integration.md
spark-submit --packages org.apache.iceberg:iceberg-spark-runtime-3.5_2.12:<ver> \
  lakehouse/spark/jobs/ingest_transitpulse.py
```

7. **Чтение из ClickHouse** (отдельный трек): [`docs/iceberg/clickhouse-iceberg.md`](../docs/iceberg/clickhouse-iceberg.md), [`docs/clickhouse/iceberg-read.md`](../docs/clickhouse/iceberg-read.md).

---

## SQL-плейлист (`sql/iceberg/`)

| # | Файл | Тема | Домен / фокус |
|---|------|------|----------------|
| 01 | `01_create_transitpulse.sql` | DDL trips, gps, corrections; MoR; days+bucket | TransitPulse |
| 02 | `02_create_marketpulse.sql` | DDL catalog, orders, clicks… | MarketPulse |
| 03 | `03_create_sensorgrid.sql` | DDL telemetry, registry; days+bucket | SensorGrid |
| 04 | `04_schema_evolution_demo.sql` | ADD / RENAME / widen / DROP COLUMN | MarketPulse catalog |
| 05 | `05_time_travel_demo.sql` | snapshots, AS OF, rollback (осторожно) | TransitPulse trips |
| 06 | `06_partitioning_evolution.sql` | hidden partitioning, `SET PARTITION SPEC` | SensorGrid + др. |
| 07 | `07_cow_mor_updates.sql` | CoW vs MoR, MERGE, deletes | TransitPulse / MarketPulse |
| 08 | `08_branching_tagging.sql` | branches, tags, идея Nessie | эксперименты тарифа / BF |
| 09 | `09_maintenance.sql` | rewrite binpack, expire, orphans | SensorGrid + TransitPulse retention |
| 10 | `10_clustering_zorder.sql` | sort order, Z-order rewrite | SensorGrid / GPS |
| 11 | `11_metadata_tables.sql` | `.snapshots`, `.files`, `.history`… | ops |
| 12 | `12_acid_concurrency_notes.sql` | optimistic commit, overwrite partition | TransitPulse |

Порядок изучения ≈ нумерация; параллельно статьи в `docs/iceberg/`. Подробнее: [`sql/iceberg/README.md`](sql/iceberg/README.md).

---

## Spark jobs

| Job | Роль | Домен |
|-----|------|-------|
| `ingest_transitpulse.py` | Landing/Parquet → append или `overwritePartitions`; MERGE corrections | TransitPulse |
| `compact_sensorgrid.py` | `rewrite_data_files` (binpack) + expire + orphans | SensorGrid |
| `expire_transitpulse_snapshots.py` | `expire_snapshots` с длинным `retain_last` (аудит) | TransitPulse |

Все три — **stubs** с закомментированным `SparkSession` builder (REST + S3A→MinIO). См. [`spark/jobs/README.md`](spark/jobs/README.md), [`docs/iceberg/spark-integration.md`](../docs/iceberg/spark-integration.md).

---

## Trino

Файл `trino/catalog/iceberg.properties`: `connector.name=iceberg`, `iceberg.catalog.type=rest`, endpoint MinIO, Parquet+ZSTD.  
Сервиса Trino в репозитории нет — конфиг для будущего контейнера/пода. См. [`trino/README.md`](trino/README.md), [`docs/iceberg/trino-integration.md`](../docs/iceberg/trino-integration.md).

---

## Связь с доменами

| Домен | Таблицы (идея) | SQL / jobs |
|-------|----------------|------------|
| **TransitPulse** | `trips`, `gps_points`, `trip_corrections` | `01`, `05`, `07`, `08`, `ingest_*`, `expire_*` |
| **MarketPulse** | `product_catalog`, `orders`, `clicks` | `02`, `04`, `07`, `10` |
| **SensorGrid** | `telemetry`, `device_registry` | `03`, `06`, `09`, `10`, `compact_*` |

На собесе: «зачем lake, если есть ClickHouse?» — **hot path** (горячий путь — низкая задержка; Kafka→MV→MergeTree, секунды) vs **cold path** (холодный путь — дешёвое долгое хранение; годы истории, эволюция схемы, multi-engine, compliance time travel).

---

## Порядок для интервью

1. [`docs/iceberg/overview.md`](../docs/iceberg/overview.md) → [`architecture.md`](../docs/iceberg/architecture.md) → [`catalog.md`](../docs/iceberg/catalog.md).
2. Разобрать DDL `01`–`03` (даже без запуска).
3. Schema / time travel / partitions / CoW-MoR: `04`–`07` + статьи.
4. Maintenance + stub jobs: `09` + `spark/jobs`.
5. Metadata + ACID: `11`–`12`.
6. Интеграции: Spark, Trino, ClickHouse docs.
7. Сравнить с hot SQL в `clickhouse/sql/`.

Чеклист: [`docs/INTERVIEW_CHECKLIST.md`](../docs/INTERVIEW_CHECKLIST.md).

---

## Документация

- Операции day-to-day: [`docs/operations/README.md`](../docs/operations/README.md)
- Spark vs Trino: [`docs/operations/spark-vs-trino.md`](../docs/operations/spark-vs-trino.md)
- Индекс Iceberg: [`docs/iceberg/README.md`](../docs/iceberg/README.md)
- Карта репо: [`docs/PROJECT_MAP.md`](../docs/PROJECT_MAP.md)
- ClickHouse hot: [`clickhouse/README.md`](../clickhouse/README.md)
- Compose / бакеты: [`compose/README.md`](../compose/README.md)
- K8s CronJob compaction (скелет): [`k8s/README.md`](../k8s/README.md)
