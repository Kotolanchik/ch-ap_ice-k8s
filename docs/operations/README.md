# Operations — практическая эксплуатация PolyLake

Как пользоваться стендом **после** того, как компоненты подняты: Compose или kind, ClickHouse, MinIO, Redpanda, генераторы, **stub** (заглушка — каркас без живого сервиса) Iceberg (Spark / Trino), Kubernetes-**manifest** (манифест — YAML описания ресурсов) и **smoke** (дымовая проверка — быстрый health-check стека).

**Источник истины по портам и именам сервисов:** [`compose/docker-compose.yml`](../../compose/docker-compose.yml).  
**Карта репо:** [`docs/PROJECT_MAP.md`](../PROJECT_MAP.md).

---

## Что уже крутится, а что — stub (заглушка)

| Компонент | Compose (`compose/`) | kind + `k8s/manifests/` | Статус |
|-----------|----------------------|-------------------------|--------|
| **MinIO** (S3-совместимое object storage) | ✅ `polylake-minio` (`pgsty/silo`) | ✅ | Бакеты: `warehouse`, `polylake-warehouse`, `clickhouse-backups`, `raw` |
| **Redpanda** (брокер с Kafka API) | ✅ `polylake-redpanda` | ✅ | Топики — bootstrap |
| **ClickHouse** + **Keeper** | ✅ CH-01 + Keeper; CH-02 с `--profile ha` | ✅ | HA smoke RMT/Distributed — см. [`RUN_LOG.md`](RUN_LOG.md) |
| **Iceberg REST Catalog** | ✅ `polylake-iceberg-rest` `:8181` | ❌ нет **Deployment** (деплой — контроллер stateless-нагрузки) | `tabulario/iceberg-rest` + MinIO `s3://warehouse/` |
| **Apache Spark** | ⚪ `polylake-spark` keep-alive | **CronJob** (задача по расписанию) со stub-образом | Python jobs — stub в `lakehouse/spark/jobs/` |
| **Trino** | ✅ `polylake-trino` `:8080` | **Ingress** (вход HTTP в кластер) → `trino` | Каталог `iceberg` → REST |
| **Airflow** | ✅ profile `analytics` `:8088` | ❌ | LocalExecutor + Postgres; DAGs в `airflow/dags/` |
| **Metabase** | ✅ profile `analytics` `:3000` | ❌ | BI → ClickHouse HTTP 8123; [`bi/README.md`](../../bi/README.md) |

Primary local stack — **Docker Compose** + `scripts/bootstrap.*` (**bootstrap** — первичный запуск). Kind — отдельный трек K8s (бинарь может отсутствовать).

---

## Страницы гайда

| Файл | Содержание |
|------|------------|
| [`day-to-day.md`](day-to-day.md) | bootstrap, ClickHouse, MinIO, Redpanda, генераторы, catalog (каталог), Spark stub, Trino, K8s, smoke — с командами |
| [`spark-vs-trino.md`](spark-vs-trino.md) | Роли Spark vs Trino, папки `lakehouse/spark` и `lakehouse/trino`, связь с ClickHouse |

Теория по слоям: [`docs/clickhouse/`](../clickhouse/README.md), [`docs/iceberg/`](../iceberg/README.md), [`docs/kubernetes/`](../kubernetes/README.md).

---

## Cheat sheet (самые частые команды)

Из **корня репозитория**, PowerShell:

```powershell
# 1) Поднять стек + бакеты + топики
.\scripts\bootstrap.ps1

# 1b) HA: второй узел ClickHouse + уже включённые REST/Trino/Spark
docker compose -f compose/docker-compose.yml --env-file compose/.env --profile ha up -d

# 1c) Analytics: Airflow + Metabase
docker compose -f compose/docker-compose.yml --env-file compose/.env --profile analytics up -d --build

# 2) Health-check
.\scripts\smoke.ps1

# 3) ClickHouse: SQL-демо
Get-Content clickhouse\sql\01_mergetree_basics.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery

# 4) MinIO Console / REST / Trino
# http://127.0.0.1:9001  (minioadmin / minioadmin)
# curl.exe http://127.0.0.1:8181/v1/config
# docker exec polylake-trino trino --execute "SHOW SCHEMAS FROM iceberg"

# 5) Топики Redpanda
docker exec polylake-redpanda rpk topic list --brokers redpanda:9092

# 6) Генераторы → data/out
.\scripts\generate-data.ps1 -Count 100

# 7) Spark: контейнер + stub jobs
docker exec polylake-spark /opt/spark/bin/spark-submit --version
python lakehouse/spark/jobs/ingest_transitpulse.py

# 8) kind (отдельный трек; нужен бинарь — см. k8s/kind/README.md)
kind create cluster --config k8s/kind/cluster.yaml
kubectl apply -f k8s/manifests/namespace.yaml,k8s/manifests/minio.yaml,k8s/manifests/redpanda.yaml,k8s/manifests/clickhouse.yaml

# 9) TTL → cold + snapshot reload demo
Get-Content clickhouse\sql\30_ttl_to_cold_volume.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery
.\scripts\demo-snapshot-reload.ps1
# Metabase: http://127.0.0.1:3000  Airflow: http://127.0.0.1:8088
```

Подробности и оговорки — в [`day-to-day.md`](day-to-day.md). TTL cold: [`docs/clickhouse/ttl-cold-volume.md`](../clickhouse/ttl-cold-volume.md). Data Vault: [`docs/datavault/README.md`](../datavault/README.md).
