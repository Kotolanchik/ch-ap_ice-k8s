# SensorGrid — IoT Domain

Сетка датчиков: устройства, телеметрия с массивами метрик, TTL hot/cold, compaction.

## Entities

| Entity | Description | Key fields |
|--------|-------------|------------|
| **device** | Устройство | `device_id`, `site_id`, `type`, `firmware`, `registered_at` |
| **telemetry** | Точка измерения | `device_id`, `ts`, `metrics` (Map/Array), `battery_pct`, `rssi` |
| **alert** | Порог/авария | `alert_id`, `device_id`, `ts`, `severity`, `code` |
| **site** | Площадка | `site_id`, `name`, `region` |

`metrics` пример: `{"temp_c": 21.4, "humidity": 55.0, "pm25": 12.0}` или параллельные Array-колонки.

## Pipelines

```
generators → high-rate telemetry JSON
          → Redpanda sensorgrid.telemetry
          → MinIO raw/sensorgrid/ (optional batch)
          → CH hot MergeTree (TTL TO VOLUME / DELETE)
          → Iceberg cold archive (phase 2)
```

## TTL strategy (core interview topic)

| Tier | Retention | Mechanism |
|------|-----------|-----------|
| **Hot** | 7 days | CH SSD volume, recent queries |
| **Warm** | 7–90 days | `TTL ts + INTERVAL 7 DAY TO VOLUME 'cold'` |
| **Cold / delete** | 90+ days | DELETE или выгрузка в Iceberg + delete from CH |

```sql
CREATE TABLE sensorgrid.telemetry
(
    device_id   String,
    ts          DateTime64(3, 'UTC'),
    temp_c      Float32,
    humidity    Float32,
    pm25        Float32,
    battery_pct UInt8,
    rssi        Int16,
    metrics     Map(String, Float32)
)
ENGINE = MergeTree
PARTITION BY toYYYYMMDD(ts)
ORDER BY (device_id, ts)
TTL ts + INTERVAL 7 DAY TO VOLUME 'cold',
    ts + INTERVAL 90 DAY DELETE;
```

*(Volumes настраиваются в `storage.xml` — phase 1+.)*

## Arrays / Maps

- **Map(String, Float32)** — гибкие метрики без ALTER на каждый сенсор.
- **Array** — batched samples в одном insert (реже для CH, чаще raw Kafka payload).
- Nested vs Map — обсудить cardinality и compression.

## Compaction

| Layer | What | Why |
|-------|------|-----|
| CH merges | parts → larger parts | query speed |
| Iceberg rewrite | small parquet files | scan efficiency |
| TTL merge | move/delete during merges | disk budget |

## Generators & seed (начальное наполнение данными)

- Generator: `data/generators/sensorgrid_gen.py`
- Фикстуры: `data/seeds/sensorgrid/` (`devices.json`, `telemetry.csv`)

## Interview angles

- TTL DELETE vs TO DISK/VOLUME — когда что.
- PARTITION `toYYYYMMDD` vs `toYYYYMM` при высоком ingest.
- ORDER BY `(device_id, ts)` — типичный IoT access pattern.
- LowCardinality для `device_type` / `site_id`.
- Dropping old partitions vs row TTL.
- Почему raw → Iceberg (cold path — холодный путь), serving (отдача данных) → CH (hot path — горячий путь) с агрессивным TTL.
