# Domains — PolyLake

Три предметные области для демонстрации разных аналитических паттернов на одном стеке (Iceberg + ClickHouse + Redpanda + MinIO).

| Domain | File | Pattern focus |
|--------|------|----------------|
| **TransitPulse** | [transitpulse.md](transitpulse.md) | Event streams, geo, fares, trip lifecycle |
| **MarketPulse** | [marketpulse.md](marketpulse.md) | Orders, dictionaries, price history |
| **SensorGrid** | [sensorgrid.md](sensorgrid.md) | High-cardinality IoT, arrays, TTL tiers |

## Shared conventions

- Events → Redpanda topics: `transitpulse.*`, `marketpulse.*`, `sensorgrid.*`
- Raw landing → MinIO bucket `raw/`
- Curated lake → Iceberg tables in `warehouse/`
- serving (отдача данных потребителям) / OLAP → ClickHouse databases `transitpulse`, `marketpulse`, `sensorgrid`
- Generators: `data/generators/*_gen.py`
- seed (начальное наполнение): `data/seeds/<domain>/`

## Why three domains?

1. **Interview breadth** — разные DDL, TTL, dict, array use-cases.
2. **Realistic pipelines** — не один «hello world» dataset.
3. **Independent demos** — можно поднять только один домен.
