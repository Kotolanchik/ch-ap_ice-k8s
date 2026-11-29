# Spark vs Trino в PolyLake

Зачем в репозитории две папки слоя **lakehouse** (озеро данных — Iceberg и compute-джобы) — [`lakehouse/spark/`](../../lakehouse/spark/) и [`lakehouse/trino/`](../../lakehouse/trino/) — и как они стыкуются с **ClickHouse** (горячий OLAP-слой).

**Честный статус v1:** оба движка в Compose **не** подняты. В репо — **stub** (заглушка — каркас без живого кластера) jobs (Spark) и пример `iceberg.properties` (Trino) плюс SQL-демо Iceberg. Ниже — целевая модель, по которой устроены артефакты и ответы на собеседовании.

---

## Короткие определения

| Движок | Что это | Типичная нагрузка |
|--------|---------|-------------------|
| **Apache Spark** | Распределённый compute для batch / micro-batch ETL (Extract-Transform-Load — извлечение, преобразование, загрузка) | Тяжёлая запись в озеро, **compaction** (компактация data-файлов), MERGE, schema evolution jobs |
| **Trino** | Федеративный SQL-движок для **интерактивных** запросов | Ad-hoc SELECT, QA lake vs витрина, **time travel** (путешествие во времени по снимку) «посмотреть срез» |
| **ClickHouse** | Колоночная СУБД для OLAP | Горячие витрины, дашборды, низкая latency агрегаций |
| **Apache Iceberg** | Табличный формат на object storage (у нас MinIO) | Общий «холодный» слой; **catalog** (каталог) указывает на metadata |

Оба (Spark и Trino) в целевой схеме ходят в **один** Iceberg REST Catalog и один **warehouse** (корневой S3-префикс таблиц) на MinIO — разные **роли compute**, одни таблицы.

---

## Почему Spark лежит в `lakehouse/spark/`

Spark — **writer / maintainer** озера:

1. **Ingest / ETL** — Redpanda или landing Parquet → append / `overwritePartitions` / MERGE в таблицы доменов (`ingest_transitpulse.py`).
2. **Compaction** (компактация — слияние мелких data-файлов) — `rewrite_data_files` (binpack), чтобы SensorGrid не утонул в tiny files (`compact_sensorgrid.py`).
3. **Maintenance** (обслуживание — регулярные работы по компактации и очистке) — `expire_snapshots`, осторожный `remove_orphan_files` (`expire_transitpulse_snapshots.py`, SQL `09_maintenance.sql`).
4. **Schema / partition evolution** — DDL и процедуры удобно гонять из Spark SQL вместе с batch-джобами.

Тяжёлые долгоживущие job’ы, большой shuffle, ночные **CronJob** (задание по расписанию) в K8s — это зона Spark, не интерактивного UI.

Файлы сейчас — **stubs** (заглушки): `build_spark()` бросает `NotImplementedError`, без кластера скрипт завершается с `OK (stub exit)`. **Scaffold** (каркас — заготовка конфигов) REST + S3A/MinIO уже в комментариях.

Документация: [`docs/iceberg/spark-integration.md`](../iceberg/spark-integration.md), [`compaction-and-maintenance.md`](../iceberg/compaction-and-maintenance.md).

---

## Почему Trino лежит в `lakehouse/trino/`

Trino — **reader / interactive SQL** над тем же озером:

1. Быстрый `SHOW` / `DESCRIBE` / ad-hoc агрегации без `spark-submit`.
2. Сверка качества: `COUNT(*)` в Iceberg vs витрина в ClickHouse.
3. **Time travel** (путешествие во времени по снимку) и metadata-таблицы «посмотреть глазами» (см. SQL `05`, `11`).
4. Объяснение планов / partition pruning на собеседовании.

В папке только **`catalog/iceberg.properties`**: куда смотрит Iceberg connector (REST URI, MinIO endpoint, ключи). Нет SQL-клиента и нет compose-сервиса — файл монтируют в будущий контейнер Trino как `etc/catalog/iceberg.properties`.

Документация: [`docs/iceberg/trino-integration.md`](../iceberg/trino-integration.md).

---

## Когда что использовать

| Задача | Инструмент |
|--------|------------|
| Ночной backfill TransitPulse, MERGE коррекций тарифа | **Spark** |
| Compaction SensorGrid, expire snapshots | **Spark** (или Spark CALL из job) |
| «Сколько поездок вчера в lake?» за 10 секунд в SQL | **Trino** |
| Сравнить lake и CH-витрину перед демо | **Trino** (+ запрос в CH) |
| Дашборд / API с p99 latency | **ClickHouse** |
| DDL первой таблицы Iceberg на курсе | Spark SQL *или* Trino — что поднято; скрипты в `lakehouse/sql/iceberg/` ближе к диалекту Spark |

Правило большого пальца: **пишем и обслуживаем озеро Spark’ом; смотрим озеро Trino; отдаём продукт из ClickHouse.**

---

## Как оба связаны с ClickHouse **serving** (отдача данных продукту)

```
Redpanda / generators / landing
        │
        ▼
   Spark (ETL, MERGE, compact)  ──writes──►  Iceberg @ MinIO
                                                    │
        ┌───────────────────────────────────────────┤
        │                                           │
        ▼                                           ▼
     Trino                                    ClickHouse
  (ad-hoc SQL)                         (горячие таблицы, MV, TTL)
        │                                           │
        └────────── QA / сверки ────────────────────┘
```

- **ClickHouse** в PolyLake — primary serving: `clickhouse/sql/*`, Kafka→MV, TTL **hot path** (горячий слой) / **cold path** (холодное озеро).
- **Iceberg** — история, evolution, compliance, дешёвое долгое хранение на MinIO.
- Чтение озера *из* ClickHouse (table function `iceberg()` / table engine) описано в docs как возможность, не как готовый runnable SQL в `clickhouse/sql/` — см. [`docs/iceberg/clickhouse-iceberg.md`](../iceberg/clickhouse-iceberg.md), [`docs/clickhouse/iceberg-read.md`](../clickhouse/iceberg-read.md).

Итог для интервью: Spark и Trino не конкурируют с ClickHouse за «кто быстрее на дашборде» — они закрывают **lakehouse** (озеро данных) compute (запись/обслуживание vs интерактив), а CH — serving.

---

## Практические указатели

| Действие | Где |
|----------|-----|
| Поднять MinIO/CH/Redpanda | [`day-to-day.md`](day-to-day.md) §1, `scripts/bootstrap.*` |
| ENV **catalog** (каталог) | `lakehouse/catalogs/rest-catalog.env.example` |
| DDL / демо SQL | `lakehouse/sql/iceberg/01`–`12` |
| Запустить stub jobs | `python lakehouse/spark/jobs/*.py` |
| Свойства Trino | `lakehouse/trino/catalog/iceberg.properties` |
| Обзор lakehouse | [`lakehouse/README.md`](../../lakehouse/README.md) |
