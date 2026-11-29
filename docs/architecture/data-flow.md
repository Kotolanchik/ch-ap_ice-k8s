# Data Flow — Kafka → Iceberg / ClickHouse

Как данные движутся от события до аналитики.

## Happy path (target)

```mermaid
sequenceDiagram
  participant G as Generator
  participant R as Redpanda
  participant M as MinIO raw
  participant I as Iceberg warehouse
  participant C as ClickHouse

  G->>R: produce JSON event
  G->>M: optional batch upload
  R->>C: Kafka engine / consumer INSERT
  R->>M: sink / periodic dump (phase 2+)
  M->>I: compact & commit snapshot
  I-->>C: query via Iceberg engine / export
  C->>C: MV, TTL merges, dict reload
```

## Paths by destination

### A. Streaming → ClickHouse (serving — отдача данных потребителям)

1. Producer пишет в topic (`sensorgrid.telemetry`, …).
2. ClickHouse **Kafka** table engine или внешний consumer → `INSERT` в MergeTree.
3. Materialized View считает агрегаты в real-near-time.
4. TTL/merges чистят hot storage.

**Когда:** дашборды, алерты, последние N дней.

### B. Streaming / batch → Iceberg (lake)

1. Events land in `raw/` (JSON/Parquet) или пишутся writer'ом напрямую.
2. Iceberg commit → новый snapshot в `warehouse/`.
3. Compaction job переписывает мелкие файлы.

**Когда:** исторический анализ, time travel, multi-engine (Spark later).

### C. Dual write (демо)

Generators умеют:

- `--out` → локальные файлы (`data/out/`)
- stub (заглушка) для MinIO (`common.upload_to_minio`)
- optional Kafka produce (если брокер доступен)

Dual-write в прод требует идемпотентности — в интервью обсуждать outbox / exactly-once limits.

## Topic map (v1)

| Topic | Domain | Value |
|-------|--------|-------|
| `transitpulse.trips` | TransitPulse | trip events JSON |
| `transitpulse.vehicles` | TransitPulse | vehicle status |
| `marketpulse.orders` | MarketPulse | order events |
| `marketpulse.prices` | MarketPulse | price points |
| `sensorgrid.telemetry` | SensorGrid | device metrics |
| `sensorgrid.alerts` | SensorGrid | alerts |

Создаются при bootstrap (первичная инициализация) — `scripts/bootstrap.*`.

## Bucket layout

```
s3://raw/<domain>/YYYY/MM/DD/...
s3://warehouse/<db>/<table>/metadata/...
s3://warehouse/<db>/<table>/data/...
s3://clickhouse-backups/<cluster>/...
```

## Failure modes (talking points)

| Failure | Mitigation |
|---------|------------|
| Broker down | Buffer to disk/`data/out`, retry |
| CH slow | Kafka lag; backpressure |
| Small Iceberg files | Scheduled rewrite_data_files |
| Duplicate events | ReplacingMergeTree / idempotent keys |

## Related

- [overview.md](overview.md)
- Domain docs under `docs/domains/`
