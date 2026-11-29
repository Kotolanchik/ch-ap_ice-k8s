# Сценарии использования Iceberg (use cases) по доменам PolyLake

## TransitPulse (мобильность)

- Сырые поездки в `transitpulse.trips` (Parquet, partition by day + route).
- **Time travel** (чтение на момент в прошлом) для аудита спорных поездок (`disputed`).
- Schema evolution: добавить `promo_code` без rewrite.
- ClickHouse читает витрины / свежий слой; Iceberg — system of record (источник истины в lake).

## MarketPulse (маркетплейс)

- `orders` + `skus` как медленно меняющиеся сущности.
- Equality deletes для GDPR (удалить buyer).
- Branch `etl_experimental` для новой ценовой модели.
- Dictionary в CH строится из актуального snapshot SKU.

## SensorGrid (IoT)

- Высокий **write amplification** (усиление записи — много мелких файлов) → часто **compaction** (`rewrite_data_files`).
- Partition evolution: hour → day при росте объёма.
- TTL-подобная политика через expire_snapshots + delete old partitions.
- **Orphan file** removal (удаление файлов-сирот) после упавших jobs.

## Связь с ClickHouse

CH = serving/OLAP; Iceberg = durable lake. Паттерн: Redpanda → (Spark/Flink) Iceberg → CH MV/витрины **или** CH `iceberg()` для ad-hoc.

Карта: [docs/architecture/data-flow.md](../architecture/data-flow.md).
