# BI над витринами ClickHouse

Каталог зарезервирован под учебный BI (Metabase **или** Apache Superset — что подключит sibling в Compose).

Глава курса: [`course/parts/wiring/05-bi-dashboards.html`](../course/parts/wiring/05-bi-dashboards.html).

## Контракт

- Источник дашбордов — **CH marts** (`demo.mart_*`), не сырой Data Vault и не «тяжёлый» Trino на CEO-экране.
- После **mart reload / snapshot switch** имена витрин стабильны; BI обновляет кеш / читает atomic EXCHANGE.
- Compose: сервис `bi` → `CLICKHOUSE_HOST=polylake-ch-01` (порт HTTP 8123).

## Ожидаемая структура

```text
bi/
  README.md
  metabase/   # либо
  superset/
```

Пока UI не поднят — в курсе достаточно описать подключение и один график TransitPulse `trips_by_city_day`.
