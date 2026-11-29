# TransitPulse — Mobility Domain

Городской транспорт / микромобильность: поездки, транспортные средства, остановки, тарифы.

## Entities

| Entity | Description | Key fields |
|--------|-------------|------------|
| **trip** | Завершённая или активная поездка | `trip_id`, `vehicle_id`, `user_id`, `start_ts`, `end_ts`, `distance_m`, `fare_cents`, `status` |
| **vehicle** | Автобус / самокат / вело | `vehicle_id`, `type`, `plate`, `capacity`, `status` |
| **stop** | Остановка / хаб | `stop_id`, `name`, `lat`, `lon`, `zone` |
| **fare** | Тарифное правило | `fare_id`, `zone_from`, `zone_to`, `base_cents`, `per_km_cents` |
| **trip_event** | Событие жизненного цикла | `event_id`, `trip_id`, `event_type` (`start`/`checkpoint`/`end`/`cancel`), `ts`, `lat`, `lon` |

## Pipelines

```
generators → JSON/CSV → (optional) Redpanda topic transitpulse.trips
                      ↘ MinIO raw/transitpulse/
                      ↘ ClickHouse INSERT / Kafka engine
Iceberg (phase 2): warehouse.transitpulse.trips / trip_events
```

1. **Ingest** — generator или Kafka consumer пишет raw.
2. **Lake** — Iceberg append-only `trip_events`, partitioned by `days(ts)`.
3. **OLAP** — CH `MergeTree` trips + MV на дневные KPI (trips, revenue, avg distance).

## ClickHouse (planned DDL sketch)

```sql
CREATE DATABASE IF NOT EXISTS transitpulse;

CREATE TABLE transitpulse.trips
(
    trip_id       UUID,
    vehicle_id    String,
    user_id       String,
    start_ts      DateTime64(3, 'UTC'),
    end_ts        Nullable(DateTime64(3, 'UTC')),
    distance_m    UInt32,
    fare_cents    UInt32,
    status        LowCardinality(String),
    start_lat     Float64,
    start_lon     Float64,
    end_lat       Nullable(Float64),
    end_lon       Nullable(Float64)
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(start_ts)
ORDER BY (status, vehicle_id, start_ts);

-- MV: daily revenue
-- CREATE MATERIALIZED VIEW ... TO transitpulse.trips_daily AS SELECT ...
```

## Iceberg tables (planned)

| Table | Partition | Notes |
|-------|-----------|-------|
| `transitpulse.trip_events` | `days(ts)` | high volume events |
| `transitpulse.trips` | `months(start_ts)` | curated facts |
| `transitpulse.stops` | none / identity | slowly changing |

## Generators & seeds

- Generator: `data/generators/transitpulse_gen.py`
- Seeds: `data/seeds/transitpulse/` (`trips.json`, `vehicles.csv`, `stops.json`)

## Interview angles

- **ORDER BY** design: filter by `status` + `vehicle_id` first.
- **PARTITION BY toYYYYMM** — pruning месячных отчётов.
- Geo: хранить lat/lon vs H3 (обсудить).
- Late events: ReplacingMergeTree по `updated_at` для trip state.
- Kafka engine vs batch INSERT для демо.
