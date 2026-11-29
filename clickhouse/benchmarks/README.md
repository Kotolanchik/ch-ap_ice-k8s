# ClickHouse Benchmarks — PolyLake

Короткие **сравнительные** SQL-сценарии: не нагрузочный стенд на миллиарды строк, а материал для интервью и **smoke** (дымовой тест — быстрая проверка, что стенд отвечает) perf на локальном **Compose** (Docker Compose — описание и запуск нескольких контейнеров). Каждый файл создаёт БД `bench`, таблицы, данные и контрольные SELECT/`system.*`.

---

## Глоссарий

| Термин | Что это |
|--------|---------|
| **benchmark (здесь)** | Воспроизводимый SQL: две схемы / два пути чтения → сравнить время, rows/bytes, размер parts. |
| **FINAL** | Модификатор SELECT для Replacing/Collapsing: дедуп/коллапс на чтении (дорого на больших данных). |
| **MV** (Materialized View) | Инкрементальная материализация при INSERT. |
| **Projection** | projection (проекция — альтернативная раскладка или агрегат внутри MergeTree). |
| **TTL** | Правила жизни данных; на merge удаляют/сворачивают parts. |

---

## Сценарии

| ID | Файл | Что сравниваем | Домен | Зачем на собесе |
|----|------|----------------|-------|-----------------|
| **B01** | `b01_mergetree_vs_replacing.sql` | Обычный **MergeTree** vs **ReplacingMergeTree** при upsert-подобных обновлениях цен; цена `FINAL` / `OPTIMIZE` | MarketPulse (SKU × seller) | «Как хранить последнюю цену и чем платим на чтении» |
| **B02** | `b02_mv_vs_projection.sql` | Incremental **MV → AggregatingMergeTree** vs **projection** (проекция — альтернативная раскладка внутри MergeTree) на агрегатах по часу | TransitPulse (поездки) | «Когда MV, когда projection, когда оба» |
| **B03** | `b03_ttl_impact.sql` | TTL DELETE WHERE + GROUP BY + DELETE → размер/число parts | SensorGrid (телеметрия) | «TTL срабатывает на merge; как смотреть `system.parts`» |

---

## Как запускать

Нужен поднятый ClickHouse после **bootstrap** (первичный подъём — `scripts/bootstrap.*` стартует Compose). HTTP **8123**, native на хосте **9002**.

```powershell
# HTTP (удобно на Windows)
curl.exe "http://localhost:8123/" --data-binary "@clickhouse/benchmarks/b01_mergetree_vs_replacing.sql"

# Через docker exec
Get-Content clickhouse\benchmarks\b01_mergetree_vs_replacing.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery

# Native с хоста (если установлен clickhouse-client)
clickhouse-client --host 127.0.0.1 --port 9002 --multiquery < clickhouse/benchmarks/b02_mv_vs_projection.sql
```

Запускайте файлы **по одному**. Они делают `DROP` своих таблиц в `bench`.

---

## Метрики для разбора

После прогона:

```sql
SELECT
    query_duration_ms, read_rows, read_bytes, result_rows, query
FROM system.query_log
WHERE type = 'QueryFinish' AND query LIKE '%bench.%'
ORDER BY event_time DESC
LIMIT 20;

SELECT table, partition, name, rows, bytes_on_disk, active
FROM system.parts
WHERE database = 'bench' AND active
ORDER BY table, partition;

SELECT * FROM system.merges WHERE database = 'bench';
```

На интервью связывайте цифры с продуктом: FINAL на витрине цен MarketPulse; MV для дашборда поездок TransitPulse; TTL rollup SensorGrid перед удалением сырых точек.

Подробнее: [`docs/clickhouse/system-tables.md`](../../docs/clickhouse/system-tables.md), [`docs/clickhouse/projections.md`](../../docs/clickhouse/projections.md), [`docs/clickhouse/ttl-complete.md`](../../docs/clickhouse/ttl-complete.md).

Обзор: [`../README.md`](../README.md).
