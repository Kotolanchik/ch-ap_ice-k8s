# Iceberg Catalogs в PolyLake

## Роль каталога

**Catalog** отвечает на вопрос: *«где metadata.json этой таблицы?»* и выполняет **атомарный commit** (сравнить-и-заменить указатель на metadata).

Без каталога движки не знают актуальную версию таблицы. Object storage хранит файлы; catalog хранит **имена** (`namespace.table`) и **указатели**.

```
Spark/Trino/CH  →  Catalog API  →  metadata location в MinIO
                                      └── warehouse/…/metadata/….json
```

---

## Типы каталогов (концепции)

### 1. REST Catalog

- HTTP API по спецификации Iceberg REST.
- Удобен для multi-engine и локальной разработки.
- В PolyLake — **основной выбор для local-first**: один сервис, MinIO как warehouse.
- Примеры реализаций: Apache Iceberg REST server, Tabular/Polaris-совместимые, Lakekeeper и др.

**Когда говорить на собесе:** «REST catalog decouples compute from metastore lock-in».

### 2. Hive Metastore (HMS)

- Классика Hadoop-экосистемы: таблицы/БД в HMS, данные в warehouse.
- Iceberg может использовать HMS как backend для хранения указателей.
- Плюс: знаком ops-командам. Минус: масштаб, HA, thrift-зависимости.

**TransitPulse:** если уже есть Hadoop/Hive в компании — миграция через HMS catalog, не через REST.

### 3. Nessie

- Git-like catalog: **branches, tags, commits** на уровне всего озера/namespace.
- Эксперименты: ветка `experiment/fare-v2` для TransitPulse без влияния на `main`.
- Отлично стыкуется с темой [branching-tagging.md](./branching-tagging.md).

### 4. AWS Glue

- Managed catalog в AWS; хорош при S3 + Glue + Athena/Spark EMR.
- В PolyLake v1 **не используем** (local MinIO), но на собесе нужно знать: Glue = serverless metastore + IAM.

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

**MarketPulse:** аналитики Trino и nightly Spark ETL должны видеть **одну и ту же** таблицу `marketpulse.orders`. REST catalog — единый source of truth для имени и metadata location; MinIO хранит Parquet; никто не «угадывает» путь руками.

**SensorGrid:** compaction CronJob на K8s коммитит новый snapshot через тот же catalog — ClickHouse external table на следующий день читает уже уплотнённые файлы.

---

## Interview Q&A

**Q: Можно ли указать путь к metadata.json вручную без catalog?**  
A: Технически HadoopTables/path-based доступ существует, но в проде нужен catalog для имён, ACL и атомарных commit.

**Q: Где живут «таблицы» — в MinIO или в catalog?**  
A: Данные и metadata-файлы — в object storage; **указатель «текущая версия» и имя** — в catalog.

**Q: Чем warehouse отличается от bucket?**  
A: Warehouse — корневой префикс/bucket, под которым catalog раскладывает `namespace/table/…`.

**Артефакты:** `lakehouse/catalogs/rest-catalog.env.example`, `lakehouse/trino/catalog/iceberg.properties`.
