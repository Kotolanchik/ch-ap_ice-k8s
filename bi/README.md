# BI — Metabase поверх ClickHouse

**Metabase** (BI — business intelligence, дашборды и ad-hoc вопросы к БД) подключается к **ClickHouse** по HTTP **8123**.

Профиль Compose: **`analytics`** (вместе с Airflow, чтобы не утяжелять базовый HA-стек).

## Подъём

```powershell
# из корня репо
docker compose -f compose/docker-compose.yml --env-file compose/.env --profile analytics up -d --build
```

| Сервис | Host port | URL |
|--------|-----------|-----|
| Metabase | **3000** | http://127.0.0.1:3000 |

Первый запуск: мастер настройки (email/password локально). Образ собирается из [`Dockerfile.metabase`](Dockerfile.metabase) с драйвером ClickHouse в `/plugins`.

## Подключение к ClickHouse

В Admin → Databases → Add database → **ClickHouse**:

| Поле | Значение |
|------|----------|
| Host | `clickhouse-01` (из Docker-сети) или `host.docker.internal` |
| Port | `8123` |
| User | `default` |
| Password | *(пусто)* |
| Database | `marts` |

Проверка с хоста:

```powershell
curl.exe "http://127.0.0.1:8123/?query=SELECT%20*%20FROM%20marts.tp_trips_daily%20LIMIT%205"
```

## Seed витрины

```powershell
Get-Content clickhouse\sql\marts\01_iceberg_snapshot_marts.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery
```

Простой вопрос в Metabase: `SELECT trip_day, sum(trips), sum(gmv_cents) FROM marts.tp_trips_daily GROUP BY 1 ORDER BY 1`.

После `scripts/demo-snapshot-reload.ps1` обновите дашборд (Refresh) — сменится `snapshot_id` / GMV.

## Если драйвер не скачался при build

Скачайте jar вручную в `bi/plugins/clickhouse.metabase-driver.jar` и смонтируйте volume (см. compose service `metabase` comments). Releases: [ClickHouse/metabase-clickhouse-driver](https://github.com/ClickHouse/metabase-clickhouse-driver/releases).
