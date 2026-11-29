# RUN_LOG — фактический лог прогонов стенда

Журнал того, что **реально** поднимали и проверяли на локальной машине (не теория).  
Формат: дата → команда / проверка → результат.

---

## 2026-11-29 — Compose lakehouse + HA ClickHouse

### Команды

```powershell
# из корня репо
docker compose -f compose/docker-compose.yml --env-file compose/.env --profile ha up -d
```

Образы (проверено `docker pull`):

| Образ | Результат |
|-------|-----------|
| `pgsty/silo:latest` | ✅ MinIO + mc |
| `tabulario/iceberg-rest:1.6.0` | ✅ (`:1.6.1` — нет на Hub) |
| `trinodb/trino:435` | ✅ |
| `apache/spark:3.5.1-java17-python3` | ✅ (`bitnami/spark:*` / `latest` — нет на Hub) |

Keeper: добавлен `listen_host` `0.0.0.0` (иначе слушался только `127.0.0.1` — CH-ноды не коннектились).  
Макросы: per-node `clickhouse/docker/macros/ch-01.xml` / `ch-02.xml`.

### `docker ps` (итог)

| Контейнер | Статус | Порты (host) |
|-----------|--------|--------------|
| `polylake-minio` | healthy | 9000–9001 |
| `polylake-redpanda` | healthy | 9092, 9644, 8081–8082 |
| `polylake-keeper-01` | healthy | 9181 |
| `polylake-ch-01` | healthy | 8123, 9002 |
| `polylake-ch-02` | healthy | 8124, 9003 |
| `polylake-iceberg-rest` | healthy | 8181 |
| `polylake-trino` | healthy | 8080 |
| `polylake-spark` | up (keep-alive) | 4040, 7077 |

Бакеты MinIO: `warehouse`, `polylake-warehouse`, `clickhouse-backups`, `raw`.

### ClickHouse HA smoke

- `system.clusters` cluster `polylake`: `clickhouse-01` + `clickhouse-02`
- `system.macros`: replica `clickhouse-01` / `clickhouse-02`
- `system.zookeeper`: пути `/keeper`, `/clickhouse` после фикса Keeper listen
- `24_distributed_and_replicated.sql` local-блок — OK
- ON CLUSTER: `ReplicatedMergeTree` + `Distributed('polylake', …)` — insert 3 rows; **оба** узла `count()=3`

### Iceberg / Trino

- `GET http://127.0.0.1:8181/v1/config` → JSON OK
- Trino: `SHOW CATALOGS` → `iceberg`, `system`
- `CREATE SCHEMA iceberg.transitpulse` → OK; `SHOW SCHEMAS FROM iceberg` → `transitpulse`

### kind

- Бинарь `kind` **не** в PATH на этой машине
- `kubectl` есть (Docker Desktop)
- Установка (Windows): `winget install Kubernetes.kind` → затем `kind create cluster --config k8s/kind/cluster.yaml`
- Не блокировали: Compose-трек закрыт без kind

### Что всё ещё stub

- `lakehouse/spark/jobs/*.py` — stub (заглушка), не полный PySpark Iceberg ETL
- Iceberg SQL `01`–`12` — вручную через Trino/Spark
- ClickHouse `iceberg()` read — нужен writer / данные в warehouse
- kind-кластер — не создан (нет бинаря)

### Как поднять HA в следующий раз

```powershell
docker compose -f compose/docker-compose.yml --env-file compose/.env --profile ha up -d
curl.exe http://127.0.0.1:8123/ping
curl.exe http://127.0.0.1:8124/ping
docker exec polylake-ch-01 clickhouse-client -q "SELECT cluster, host_name FROM system.clusters WHERE cluster='polylake'"
```
