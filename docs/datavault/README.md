# Data Vault 2.0 — TransitPulse в ClickHouse

**Data Vault 2.0** (хранилище «хранилище-сейф» — моделирование сырых бизнес-ключей, связей и истории атрибутов) для домена **TransitPulse** (мобильность: поездки и транспортные средства).

Реализация — **ClickHouse** (колоночная СУБД для OLAP), не Postgres: тот же учебный стенд, что и остальной PolyLake.

## Сущности

| Тип DV | Таблица | Смысл |
|--------|--------|-------|
| Raw | `dv_raw.tp_trip_events`, `dv_raw.tp_vehicles` | Append-only staging (сырой слой) |
| Hub | `dv.hub_trip`, `dv.hub_vehicle` | Бизнес-ключ (`trip_id` / `vehicle_id`) + `hk_*` |
| Link | `dv.link_trip_vehicle` | Связь trip↔vehicle |
| Satellite | `dv.sat_trip_details`, `dv.sat_vehicle_details` | Описательные атрибуты + история по `load_dts` |

```text
dv_raw.* ──load──► hub_* / link_* / sat_*
                      │
                      └── BI / marts читают «текущий» срез (argMax / FINAL)
```

## SQL (порядок)

Каталог: [`clickhouse/sql/datavault/`](../../clickhouse/sql/datavault/)

```powershell
Get-Content clickhouse\sql\datavault\01_raw_transitpulse.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery
Get-Content clickhouse\sql\datavault\02_hubs.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery
Get-Content clickhouse\sql\datavault\03_links.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery
Get-Content clickhouse\sql\datavault\04_satellites.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery
```

## Satellite load pattern (паттерн загрузки сателлита)

1. **Hash key** (`hk_*`) = `lower(hex(MD5(business_key)))` — стабильный суррогат.
2. **hashdiff** = MD5 конкатенации атрибутов — «изменилось ли содержимое».
3. Пишем **новую строку** при каждом изменении (не UPDATE in-place) + `load_dts`, `record_source`.
4. Движок: `ReplacingMergeTree(load_dts)` или история `ORDER BY (hk, load_dts)`.
5. **Текущее состояние:** `argMax(attr, load_dts)` / `FINAL` / окно `row_number`.
6. **Идемпотентность (повторный прогон без дублей бизнес-эффекта):** повторный INSERT с тем же hashdiff допустим; merge/FINAL оставляет последнюю версию. В проде — watermark / CDC filter, чтобы не сканировать весь raw.

Пример коррекции fare в `04_satellites.sql`: новая строка `record_source='correction'`, история видна `ORDER BY load_dts`.

## Связь с озером и BI

- Iceberg **snapshot** (снимок состояния таблицы) → staging/marts: DAG `iceberg_snapshot_to_ch_marts`, скрипт `scripts/demo-snapshot-reload.*`.
- Metabase смотрит на mart-таблицы (не обязательно напрямую на DV); DV — учебный «сырой vault» перед витринами.

## Интервью — одной фразой

> Hub хранит «кто/что» (ключ), Link — «с кем связан», Satellite — «какие атрибуты и как менялись во времени»; загрузка сателлита — append + hashdiff, не перетирание строки.
