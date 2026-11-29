# Каталоги Iceberg (catalog — реестр имён таблиц и указателей на metadata)

## Роль каталога

**Catalog** отвечает на вопрос: *«где metadata.json этой таблицы?»* и выполняет **атомарный commit** (сравнить-и-заменить указатель на metadata).

Без каталога движки не знают актуальную версию таблицы. **Object storage** (объектное хранилище — S3/MinIO) хранит файлы; catalog хранит **имена** (`namespace.table`) и **указатели**.

```
Spark/Trino/CH  →  Catalog API  →  metadata location в MinIO
                                      └── warehouse/…/metadata/….json
```

---

## Типы каталогов (концепции)

### 1. REST Catalog

- HTTP API по спецификации Iceberg REST.
- Удобен для multi-engine и локальной разработки.
- В PolyLake — **основной выбор для local-first**: один сервис, MinIO как **warehouse** (корневой префикс озера для metadata и data).
- Примеры реализаций: Apache Iceberg REST server, Tabular/Polaris-совместимые, Lakekeeper и др.

**Когда говорить на собесе:** «REST catalog decouples compute from metastore lock-in».

### 2. Hive Metastore (HMS)

**Hive Metastore** (HMS — служба метаданных Hive, Thrift API) хранит **имена** БД/таблиц и **location** metadata Iceberg как внешние таблицы. Классика Hadoop: Hive/Spark пишут через HMS; Iceberg catalog-реализация поверх HMS делает CAS-commit через замену location.

| | REST | HMS |
|--|------|-----|
| Привязка | Нейтральный HTTP | Hadoop Thrift, часто Kerberos |
| Multi-engine | Spark, Trino, Flink | Spark/Trino (нужен Iceberg HMS catalog) |
| Ops | Отдельный REST-сервис | HA MySQL/Postgres для HMS + lock provider |
| PolyLake default | **Да** | Опционально для brownfield |

**TransitPulse:** если уже есть Hadoop/Hive — Iceberg **поверх** HMS, данные в MinIO/S3; REST не обязателен, но REST проще для greenfield kind-кластера.

### 3. Nessie

- Git-like catalog: **branches, tags, commits** на уровне всего озера/namespace.
- Эксперименты: ветка `experiment/fare-v2` для TransitPulse без влияния на `main`.
- Отлично стыкуется с темой [branching-tagging.md](./branching-tagging.md).

### 4. AWS Glue

**AWS Glue** (управляемый Data Catalog в облаке Amazon) — serverless **metastore** + интеграция с **IAM** (Identity and Access Management — политики доступа AWS). Iceberg-таблицы регистрируются в Glue; Athena/EMR/Spark читают через Glue catalog.

На собесе: Glue ≈ HMS-as-a-service для S3; commit semantics те же (pointer swap), но без self-hosted REST/HMS. В PolyLake v1 **не используем** (local MinIO); при миграции в AWS — тот же DDL, другой `catalog-impl`.

| Glue | REST (local) |
|------|----------------|
| IAM, Lake Formation | ключи MinIO в Secret |
| Региональный endpoint | `localhost:8181` |
| Billing per request | self-host |

### 5. JDBC / прочие

- Catalog на PostgreSQL/MySQL (указатели в SQL-таблицах).
- Иногда для простых self-hosted сценариев.

---

## Локальный REST Catalog + MinIO (PolyLake stub)

Цель: warehouse в MinIO bucket `polylake-warehouse`, catalog слушает REST, Spark/Trino указывают на него.

Пример переменных: `lakehouse/catalogs/rest-catalog.env.example`.

Типичные настройки клиента Spark:

```properties
spark.sql.catalog.polylake=org.apache.iceberg.spark.SparkCatalog
spark.sql.catalog.polylake.type=rest
spark.sql.catalog.polylake.uri=http://iceberg-rest:8181/
spark.sql.catalog.polylake.warehouse=s3://polylake-warehouse/
spark.sql.catalog.polylake.io-impl=org.apache.iceberg.aws.s3.S3FileIO
spark.hadoop.fs.s3a.endpoint=http://minio:9000
spark.hadoop.fs.s3a.path.style.access=true
spark.hadoop.fs.s3a.access.key=minioadmin
spark.hadoop.fs.s3a.secret.key=minioadmin
```

Namespaces в PolyLake:

| Namespace | Домен |
|-----------|-------|
| `transitpulse` | поездки, GPS, коррекции |
| `marketpulse` | заказы, клики, каталог |
| `sensorgrid` | телеметрия, алерты |

Создание:

```sql
CREATE NAMESPACE IF NOT EXISTS polylake.transitpulse;
CREATE NAMESPACE IF NOT EXISTS polylake.marketpulse;
CREATE NAMESPACE IF NOT EXISTS polylake.sensorgrid;
```

---

## Commit path (важно для интервью)

1. Writer планирует новый snapshot (новые data/delete files + manifests).
2. Пишет новые metadata-файлы в object storage.
3. Вызывает catalog `commit`: «замени metadata pointer с версии A на B **только если** текущая всё ещё A».
4. Конфликт → retry (optimistic concurrency). См. [concurrency-and-isolation.md](./concurrency-and-isolation.md).

Если catalog недоступен — **нельзя надёжно коммитить**, даже если MinIO жив.

---

## Сравнение для ответа на собесе

| Catalog | Multi-engine | Branches | Ops complexity | PolyLake |
|---------|--------------|----------|----------------|----------|
| REST | Отлично | Зависит от реализации | Средняя | **Да (local)** |
| HMS | Хорошо | Нет из коробки | Высокая (HA) | Опционально |
| Nessie | Хорошо | **Да** | Средняя | Демо branching |
| Glue | AWS-centric | Ограничено | Низкая в AWS | Теория |

---

## Product use-case

**MarketPulse:** аналитики Trino и nightly Spark ETL должны видеть **одну и ту же** таблицу `marketpulse.orders`. REST catalog — единый **source of truth** (единый источник имён и указателей) для имени и metadata location; MinIO хранит Parquet; никто не «угадывает» путь руками.

**SensorGrid:** **compaction** (компактация) CronJob на K8s коммитит новый snapshot через тот же catalog — ClickHouse external table на следующий день читает уже уплотнённые файлы.

---

## Interview Q&A

**Q: Можно ли указать путь к metadata.json вручную без catalog?**  
A: Технически HadoopTables/path-based доступ существует, но в проде нужен catalog для имён, ACL и атомарных commit.

**Q: Где живут «таблицы» — в MinIO или в catalog?**  
A: Данные и metadata-файлы — в object storage; **указатель «текущая версия» и имя** — в catalog.

**Q: Чем warehouse отличается от bucket?**  
A: Warehouse — корневой префикс/bucket, под которым catalog раскладывает `namespace/table/…`.

**Артефакты:** `lakehouse/catalogs/rest-catalog.env.example`, `lakehouse/trino/catalog/iceberg.properties`.
