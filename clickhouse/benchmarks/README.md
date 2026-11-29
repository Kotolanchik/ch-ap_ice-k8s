# ClickHouse Benchmarks (PolyLake)

Локальные сценарии сравнения движков и паттернов для интервью и smoke-perf.

## Сценарии

| ID | Файл | Что сравниваем | Домен |
|----|------|----------------|-------|
| B01 | `b01_mergetree_vs_replacing.sql` | MergeTree vs ReplacingMergeTree при upsert-нагрузке | MarketPulse (цены SKU) |
| B02 | `b02_mv_vs_projection.sql` | Incremental MV vs Projection на одних и тех же агрегатах | TransitPulse (поездки/час) |
| B03 | `b03_ttl_impact.sql` | Влияние TTL DELETE / GROUP BY на размер parts | SensorGrid (телеметрия) |

## Как запускать

```bash
# Compose должен быть поднят (ClickHouse на :8123)
clickhouse-client --host localhost --port 9000 < clickhouse/benchmarks/b01_mergetree_vs_replacing.sql
```

Или через HTTP:

```bash
curl 'http://localhost:8123/' --data-binary @clickhouse/benchmarks/b01_mergetree_vs_replacing.sql
```

## Метрики для разбора на интервью

- `system.query_log`: `query_duration_ms`, `read_rows`, `read_bytes`
- `system.parts`: `rows`, `bytes_on_disk`, `active`
- `system.merges`: длительность merge после Replacing/TTL

См. также: [docs/clickhouse/system-tables.md](../../docs/clickhouse/system-tables.md).
