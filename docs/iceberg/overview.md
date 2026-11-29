# Apache Iceberg: обзор для PolyLake

## Что такое Iceberg

**Apache Iceberg** — это **table format** (формат таблицы) для data lake: открытая спецификация метаданных + набор контрактов для движков (Spark, Flink, Trino, Flink, ClickHouse и др.), чтобы работать с данными в object storage как с **ACID-таблицами**.

Iceberg **не** хранит сами строки сам по себе и **не** является СУБД. Данные лежат в файлах (обычно Parquet) в S3/MinIO; Iceberg описывает:

- какие файлы входят в текущую версию таблицы;
- схему (имена, типы, field IDs);
- партиционирование;
- статистику для pruning;
- историю **snapshot** (снимков состояния таблицы) для **time travel** (чтение данных на момент в прошлом) и rollback.

В PolyLake Iceberg — слой **долговечного lakehouse** (озёрного склада — таблицы с ACID над object storage): сырые и обогащённые события TransitPulse / MarketPulse / SensorGrid живут в MinIO, а ClickHouse держит горячие витрины.

---

## Table format vs file format

| Понятие | Примеры | Отвечает на вопрос |
|---------|---------|--------------------|
| **File format** | Parquet, ORC, Avro, CSV | Как закодирована одна порция данных на диске |
| **Table format** | Iceberg, Delta Lake, Hudi, Hive tables | Как набор файлов образует таблицу с версиями, схемой, партициями, транзакциями |

Частая ошибка на собесе: «Iceberg — это как Parquet». Нет: **Parquet = кодирование колонок**, **Iceberg = каталог версий и метаданных над файлами**.

Минимальная иерархия Iceberg (подробно с диаграммами и pruning: [architecture.md](./architecture.md)):

```
Catalog (каталог: имя таблицы → metadata location)
  └── metadata.json (текущий указатель на snapshot)
        └── Snapshot N
              └── Manifest list
                    └── Manifest files
                          └── Data files (+ delete files)
```

Каждый успешный commit создаёт **новый snapshot**. Читатели видят согласованный снимок; писатели не перезаписывают «живой» metadata in-place без **CAS** (compare-and-swap — атомарная замена указателя) / optimistic check. Транзакции: [acid-transactions.md](./acid-transactions.md).

---

## Зачем Iceberg PolyLake (продуктово)

Без **table format** озеро — набор несвязанных Parquet и путей: нет единой версии, сложны concurrent writers, аудит «кто перезаписал папку» почти невозможен. **ACID**-семантика Iceberg снимает это для **object storage** (MinIO) без поднятия тяжёлой **RDBMS** (relational database — классическая SQL-СУБД) как центра данных.

| Домен | Боль без table format | Что даёт Iceberg |
|-------|----------------------|------------------|
| **TransitPulse** | GPS/поездки льются мелкими файлами; споры по тарифу требуют «как было вчера» | Time travel, **compaction** (компактация), ACID append, MERGE тарифов |
| **MarketPulse** | Каталог SKU меняет атрибуты еженедельно | Schema evolution без полного rewrite; CoW/MoR для заказов |
| **SensorGrid** | Меняем гранулярность партиций (час → день) при росте объёма | Partition evolution без переписывания истории; sort/clustering |

Первый hands-on: [first-table.md](./first-table.md). Операционная диагностика: [metadata-tables.md](./metadata-tables.md).

---

## Iceberg vs Hive tables

| Аспект | Hive (классика) | Iceberg |
|--------|-----------------|---------|
| Список файлов | Часто directory listing / партиции как пути | Манифесты: явный список файлов |
| Schema evolution | Ломкое: rename/reorder часто ломают читателей | Field IDs → безопасные rename/reorder |
| Partition evolution | Смена ключа = rewrite / новые пути | Evolve spec, старые данные остаются |
| Concurrent writes | Слабее / зависит от Metastore | Optimistic concurrency на snapshot |
| Time travel | Обычно нет из коробки | Snapshots из коробки |
| Hidden partitioning | Нет (значения в пути) | Partition transform скрыт от пользователя |

Hive Metastore **можно** использовать как **catalog backend** для Iceberg — это не то же самое, что «Hive table format».

---

## Iceberg vs Delta Lake vs Apache Hudi (кратко)

| | Iceberg | Delta Lake | Hudi |
|--|---------|------------|------|
| Экосистема | Vendor-neutral, широкий engine support | Сильный Databricks/Spark | Сильный upsert/streaming (Uber-корни) |
| Метаданные | Manifests + snapshots | Transaction log (`_delta_log`) | Timeline + file groups |
| Deletes | Position / equality delete files (V2+) | Deletion vectors / rewrite | MoR/CoW file groups |
| Multi-engine | Spark, Flink, Trino, CH, Impala… | Исторически Spark-first (расширяется) | Spark/Flink-first |
| Branches/tags | Есть (и Nessie как catalog) | Есть (Delta) | Есть (разные модели) |

Для PolyLake выбран **Iceberg**: открытый стандарт, удобный REST catalog локально, чтение из ClickHouse и Trino, без привязки к одному вендору.

---

## Слои в архитектуре PolyLake

```
Producers (generators / Kafka Redpanda)
        │
        ▼
  Spark / Flink jobs  ──writes──►  Iceberg tables (MinIO)
        │                                │
        │                                ├── Trino (ad-hoc SQL)
        │                                └── ClickHouse (lake read / ETL в MergeTree)
        ▼
  Hot path (опционально): Kafka → ClickHouse MergeTree напрямую
```

Правило интервью: **Iceberg = system of record для lake**, **ClickHouse = system of serve для latency-sensitive OLAP**.

---

## Ключевые гарантии (что сказать на собесе)

1. **Snapshot isolation** для читателей: запрос видит один snapshot.
2. **Serializable commits** через атомарный swap metadata pointer (optimistic).
3. **Schema by field ID**, не по позиции/имени файла.
4. **Partition pruning** без обязательного знания partition columns в каждом SELECT (hidden partitioning).
5. **Expirable history**: snapshots можно expire, orphan files — чистить отдельно.

---

## Interview Q&A

**Q: Iceberg — это хранилище?**  
A: Нет. Это спецификация таблицы и метаданных над object storage + реализации в compute-движках.

**Q: Можно ли хранить Iceberg на HDFS?**  
A: Да, но в PolyLake и в проде чаще S3-compatible (MinIO / YOS / AWS S3).

**Q: Чем snapshot отличается от партиции?**  
A: Партиция — способ раскладки данных для pruning; snapshot — версия всей таблицы на момент commit.

**Q: Зачем field ID?**  
A: Чтобы rename/reorder колонок не ломали читателей старых Parquet-файлов.

**Связанные артефакты:** `lakehouse/sql/iceberg/01_create_*.sql`, `docs/kubernetes/` (где крутятся jobs).
