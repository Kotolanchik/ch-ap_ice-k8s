# Архитектура метаданных Apache Iceberg

> **Сначала mental model:** [`docs/architecture/iceberg-internals.md`](../architecture/iceberg-internals.md) — immutable files, ACID, CoW/MoR, maintenance. Этот файл — детальная иерархия metadata.

**Apache Iceberg** (открытая спецификация *table format* — формата таблицы для data lake) описывает не байты в Parquet, а **иерархию метаданных**, по которой движки находят согласованный снимок данных. В PolyLake (TransitPulse / MarketPulse / SensorGrid) эта иерархия лежит в **MinIO** (S3-compatible object storage — хранилище объектов, совместимое с Amazon S3), а **REST catalog** (каталог по HTTP API) хранит указатель на «кончик» таблицы.

---

## Зачем понимать слои

На собесе просят нарисовать путь от `INSERT` до чтения. На проде — понять, почему вырос `metadata/`, зачем **manifest** (манифест — перечень data/delete files), и где **pruning** (отсечение лишних файлов по статистике). Один запрос Trino к `sensorgrid.telemetry` поднимает **catalog** (каталог метаданных) → table metadata → snapshot → manifest list → manifests → data files.

---

## Иерархия (сверху вниз)

```
┌─────────────────────────────────────────────────────────────────┐
│ Catalog (REST / HMS / Glue)                                     │
│   transitpulse.trips  →  uri: s3://…/metadata/00012-….json    │
└───────────────────────────────┬─────────────────────────────────┘
                                │
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│ Table metadata (metadata.json, v1, v2, …)                       │
│   schema, partition-spec, sort-order, snapshots[], refs        │
│   current-snapshot-id  →  один выбранный snapshot               │
└───────────────────────────────┬─────────────────────────────────┘
                                │
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│ Snapshot (снимок — неизменяемая версия таблицы на момент commit) │
│   snapshot-id, timestamp, summary (added-files, …)              │
│   manifest-list  →  путь к списку манифестов                    │
└───────────────────────────────┬─────────────────────────────────┘
                                │
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│ Manifest list (список манифестов для этого snapshot)            │
│   агрегат partition stats, ссылки на manifest-файлы           │
└───────────────────────────────┬─────────────────────────────────┘
                                │
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│ Manifest files (манифесты — перечень data/delete files)         │
│   путь файла, partition, column stats (min/max/nulls), status   │
└───────────────────────────────┬─────────────────────────────────┘
                                │
                ┌───────────────┴───────────────┐
                ▼                               ▼
┌───────────────────────────┐   ┌───────────────────────────┐
│ Data files (Parquet/ORC)  │   │ Delete files (format v2+) │
│ строки домена             │   │ position / equality       │
└───────────────────────────┘   └───────────────────────────┘
```

Каждый **успешный commit** добавляет новый **snapshot** и новый файл **table metadata**; catalog атомарно переключает указатель. Старые metadata и snapshot остаются для **time travel** (чтение прошлых версий).

---

## Слои подробнее

### 1. Catalog

Отвечает на: *какой `metadata.json` сейчас актуален для `marketpulse.orders`?* Данные и metadata-файлы физически в bucket; catalog — **имена и CAS-commit** (compare-and-swap). См. [catalog.md](./catalog.md).

### 2. Table metadata

JSON в `…/table/metadata/NNNNN-uuid.metadata.json`:

- **Schema** с **field ID** (идентификаторы полей) — основа [schema evolution](./schema-evolution.md).
- **Partition spec** (спецификация партиций) и история spec-id для [partition evolution](./partition-evolution.md).
- **Sort order** / clustering — см. [clustering-zorder.md](./clustering-zorder.md).
- Массив **snapshots** и **snapshot refs** (ветки `main`, теги).
- Указатель **current-snapshot-id** (или ref `main`).

Версионирование файлов: при каждом commit пишется **новый** metadata-файл с инкрементом номера — append-only журнал состояния таблицы.

### 3. Snapshot

**Snapshot** — логическая версия **всей** таблицы:

| Поле (концепт) | Смысл |
|----------------|--------|
| `snapshot-id` | Уникальный ID; используется в `VERSION AS OF` |
| `timestamp-ms` | Момент commit |
| `summary` | Операция (`append`, `overwrite`, …), счётчики файлов |
| `manifest-list` | Ссылка на manifest list AVRO |

**TransitPulse:** после коррекции тарифа MERGE создаёт snapshot с delete files — аудит через `.snapshots` / `.history`.

### 4. Manifest list

Один файл на snapshot: список manifest-файлов + **сводная статистика по партициям** для грубого pruning ещё до открытия каждого manifest.

### 5. Manifest

Манифест перечисляет **data files** и **delete files** с:

- partition tuple (значения transforms, например `days(event_ts)=20456`);
- column metrics (min/max, null count) — **file pruning** без чтения Parquet;
- status (added/existing/deleted).

**SensorGrid:** запрос `WHERE event_ts > yesterday` отсекает manifest по partition stats, затем файлы по `event_ts` min/max.

### 6. Data files и delete files

- **Data files** — обычно **Parquet** (columnar file format — колоночный формат файла).
- **Delete files** (Iceberg v2) — **position deletes** (позиция строки в файле) или **equality deletes** (предикат по ключу). См. [row-level-updates.md](./row-level-updates.md).

Читатель сначала выбирает data files, затем применяет deletes (режим **MoR** — Merge-on-Read, слияние при чтении).

---

## Физический layout в MinIO (PolyLake)

Типичный префикс warehouse:

```
s3://polylake-warehouse/
  transitpulse/trips/
    metadata/
      00001-xxx.metadata.json
      00002-xxx.metadata.json
      snap-123.avro                    # manifest list
      manifest-abc.avro
    data/
      trip_start_day=20456/city_bucket=3/uuid.parquet
```

Пути data могут включать partition human-readable сегменты; **истинная** партиция — в metadata (hidden partitioning).

---

## Commit в одной картинке (writer)

1. Записать новые **data/delete** файлы в object storage.
2. Записать новые **manifests** + **manifest list**.
3. Записать новый **table metadata** с новым snapshot.
4. **Catalog commit:** заменить pointer только если база не изменилась → [acid-transactions.md](./acid-transactions.md).

При abort между шагами 1–3 остаются **orphan files** (сиротские файлы без ссылки в snapshot) — чистка через **maintenance** (обслуживание — компактация и очистка).

---

## Продуктовые якоря

| Домен | Таблица | Где «болит» metadata |
|-------|---------|----------------------|
| **TransitPulse** | `trips` | MoR deletes → больше manifest entries; нужен **compaction** |
| **MarketPulse** | `orders` | Частые append → много мелких файлов → manifest churn |
| **SensorGrid** | `telemetry` | Высокий ingest → огромные manifest lists без binpack |

---

## Системные metadata-таблицы

Spark/Trino: `table.snapshots`, `table.files`, `table.manifests`, … — зеркало тех же слоёв в SQL. См. [metadata-tables.md](./metadata-tables.md).

---

## Interview Q&A

**Q: Manifest list vs manifest?**  
A: List — индекс manifest-файлов на snapshot; manifest — список data/delete files с метриками.

**Q: Где schema — в Parquet или Iceberg?**  
A: Каноническая schema в table metadata (field IDs); Parquet хранит projection на момент записи.

**Q: Почему не listing каталога S3 как в старом Hive?**  
A: Listing дорогой и гонки при concurrent writers; manifests дают явный membership и stats.

**Артефакты:** `lakehouse/sql/iceberg/11_metadata_tables.sql`, `docs/iceberg/first-table.md`.