# Metadata tables (системные таблицы метаданных): snapshot (снимки), files, manifests, history, partitions

Движки с **Iceberg SQL extensions** (расширения SQL для `table.snapshots` и т.п.) экспонируют **metadata tables** — виртуальные таблицы `table.$имя`, отражающие слои метаданных — без обхода S3 вручную.

В PolyLake это основной инструмент **операторов** и **интервью**: отладить **ingest** (приём данных в lake) **TransitPulse**, размер озера **MarketPulse**, skew партиций **SensorGrid**.

Слои «снизу вверх»: [architecture.md](./architecture.md).

---

## Синтаксис (Spark / Trino)

Для таблицы `transitpulse.trips`:

| Таблица | Назначение |
|---------|------------|
| `transitpulse.trips.snapshots` | Все snapshots (id, time, operation, summary) |
| `transitpulse.trips.history` | Линейная история commits (как audit log) |
| `transitpulse.trips.files` | Data/delete files + размеры, partition |
| `transitpulse.trips.manifests` | Manifest files, ссылки, lengths |
| `transitpulse.trips.partitions` | Агрегаты по partition values |
| `transitpulse.trips.all_data_files` | Расширенный список data files (версии API) |
| `transitpulse.trips.all_manifests` | Все manifests через историю |

Точный набор зависит от версии; на собесе достаточно **snapshots, files, history, partitions**.

---

## `$snapshots` / `.snapshots`

Колонки (типично):

- `committed_at` / `made_current_at`
- `snapshot_id`
- `operation` — `append`, `replace`, `overwrite`, …
- `summary` — map: `added-data-files`, `deleted-data-files`, `added-delete-files`, …

**TransitPulse:** найти commit после спорного MERGE:

```sql
SELECT snapshot_id, committed_at, operation, summary
FROM transitpulse.trips.snapshots
WHERE operation IN ('delete', 'overwrite')
ORDER BY committed_at DESC
LIMIT 20;
```

Используется с [time-travel.md](./time-travel.md): `VERSION AS OF snapshot_id`.

---

## `$history` / `.history`

Упрощённая **хронология** смен текущего snapshot (аналог git log для таблицы):

```sql
SELECT *
FROM marketpulse.orders.history
ORDER BY made_current_at DESC;
```

Удобно для дашборда «частота коммитов» (слишком частый micro-batch → раздувание metadata).

---

## `$files` / `.files`

Каждая строка — **data file** или **delete file**:

- `file_path`, `file_format`
- `record_count`, `file_size_in_bytes`
- `partition` (struct)
- Column stats (версия-зависимо)

**SensorGrid:** найти мелкие файлы (< 10 MB):

```sql
SELECT file_path, file_size_in_bytes, record_count, partition
FROM sensorgrid.telemetry.files
WHERE file_size_in_bytes < 10485760
ORDER BY file_size_in_bytes;
```

Вход для решения о `rewrite_data_files`.

---

## `$manifests` / `.manifests`

Пути manifest AVRO, partition summaries, количество entries — диагностика **manifest bloat** (слишком много манифестов на snapshot).

---

## `$partitions` / `.partitions`

Агрегат по **partition spec**: file count, total size, record count.

```sql
SELECT partition, file_count, total_data_file_size_in_bytes
FROM sensorgrid.telemetry.partitions
ORDER BY total_data_file_size_in_bytes DESC;
```

Выявляет **hot partition** (один device bucket) или пустые партиции после evolution.

---

## Связь с maintenance (обслуживание таблицы)

| Наблюдение в metadata table | Действие |
|------------------------------|----------|
| Много tiny files в `.files` | `rewrite_data_files` binpack/sort |
| Длинная `.history` | `expire_snapshots` |
| Много delete files | MoR compaction, [row-level-updates.md](./row-level-updates.md) |
| Orphans вне `.files` | `remove_orphan_files` (осторожно) |

См. `lakehouse/sql/iceberg/09_maintenance.sql`, `11_metadata_tables.sql`.

---

## Trino vs Spark

Оба поддерживают metadata tables; имена схемы могут отличаться (`$files` в одном движке vs `.files` в другом). В PolyLake SQL-артефакты ориентированы на **Spark SQL**.

---

## Interview Q&A

**Q: Чем history отличается от snapshots?**  
A: History — последовательность **текущих** версий; snapshots — полный каталог всех не истёкших snapshot-id.

**Q: Можно ли JOIN `.files` с данными?**  
A: Обычно нет бизнес-join; это ops. Для расследования — коррелируют `snapshot_id` и time travel.

**Q: Где смотреть delete files?**  
A: В `.files` с типом delete; в snapshot summary — `added-delete-files`.

**Артефакты:** `05_time_travel_demo.sql` (snapshots/history), `11_metadata_tables.sql`.