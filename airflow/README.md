# Apache Airflow — учебный оркестратор PolyLake

**Apache Airflow** (оркестратор DAG — графов задач по расписанию/триггеру) в Compose с профилем **`analytics`**: **LocalExecutor** + **Postgres** metastore (метахранилище Airflow).

## Подъём

```powershell
docker compose -f compose/docker-compose.yml --env-file compose/.env --profile analytics up -d
```

| Сервис | Host port | URL / notes |
|--------|-----------|-------------|
| airflow-webserver | **8088** | http://127.0.0.1:8088 — login `admin` / `admin` |
| airflow-scheduler | — | LocalExecutor workers in-process |
| airflow-postgres | **5433** | metastore (не путать с бизнес-БД) |

Первый старт: сервис `airflow-init` делает `airflow db migrate` + создаёт пользователя.

## DAG ids

| dag_id | Назначение |
|--------|------------|
| `ch_ttl_cold_monitor` | Документирует TTL → cold volume; читает `system.disks` |
| `iceberg_snapshot_to_ch_marts` | Snapshot/seed → `staging.*` → `marts.*` |
| `reload_marts_from_snapshot` | conf `snapshot_id` / `simulate_bad` → truncate/reload marts |

DAGs: каталог [`airflow/dags/`](dags/) (mount в контейнеры).

## Практики в комментариях DAG

- **Идемпотентность** — повторный прогон с тем же `snapshot_id` даёт тот же mart.
- **Backfill** — `catchup=False`; учебные DAG без календарной истории; time travel через conf snapshot/tag.
- **Не ломаем HA Compose** — профиль `analytics` опционален; базовый стек без Airflow как раньше.
