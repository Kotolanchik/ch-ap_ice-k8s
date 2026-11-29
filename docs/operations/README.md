# Operations — практическая эксплуатация PolyLake

Как пользоваться стендом **после** того, как компоненты подняты: Compose или kind, ClickHouse, MinIO, Redpanda, генераторы, **stub** (заглушка — каркас без живого сервиса) Iceberg (Spark / Trino), Kubernetes-**manifest** (манифест — YAML описания ресурсов) и **smoke** (дымовая проверка — быстрый health-check стека).

**Источник истины по портам и именам сервисов:** [`compose/docker-compose.yml`](../../compose/docker-compose.yml).  
**Карта репо:** [`docs/PROJECT_MAP.md`](../PROJECT_MAP.md).

---

## Что уже крутится, а что — stub (заглушка)

| Компонент | Compose (`compose/`) | kind + `k8s/manifests/` | Статус |
|-----------|----------------------|-------------------------|--------|
| **MinIO** (S3-совместимое object storage) | ✅ `polylake-minio` | ✅ | Работает; бакеты создаёт `minio-init` / bootstrap |
| **Redpanda** (брокер с Kafka API) | ✅ `polylake-redpanda` | ✅ | Работает; топики — bootstrap |
| **ClickHouse** + **Keeper** | ✅ `polylake-ch-01`, `polylake-keeper-01` | ✅ | Работает; SQL `01`–`27` |
| **Iceberg REST Catalog** | ❌ нет сервиса | ❌ нет **Deployment** (деплой — контроллер stateless-нагрузки) | Только ENV-пример + ConfigMap URI |
| **Apache Spark** | ❌ нет | **CronJob** (задача по расписанию) со stub-образом | Jobs — Python stubs в `lakehouse/spark/jobs/` |
| **Trino** | ❌ нет | **Ingress** (вход HTTP в кластер) → `trino` (заглушка) | Только `lakehouse/trino/catalog/iceberg.properties` |

Primary local stack v1 — **Docker Compose** + `scripts/bootstrap.*` (**bootstrap** — первичный запуск: сервисы, бакеты, топики). Kind — параллельный учебный трек K8s.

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

# 2) Health-check
.\scripts\smoke.ps1

# 3) ClickHouse: SQL-демо
Get-Content clickhouse\sql\01_mergetree_basics.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery

# 4) MinIO Console
# http://127.0.0.1:9001  (minioadmin / minioadmin)

# 5) Топики Redpanda
docker exec polylake-redpanda rpk topic list --brokers redpanda:9092

# 6) Генераторы → data/out
.\scripts\generate-data.ps1 -Count 100

# 7) Spark stubs (без кластера — каркас)
python lakehouse/spark/jobs/ingest_transitpulse.py

# 8) kind (отдельный трек; не параллельно с Compose на тех же портах без нужды)
kind create cluster --config k8s/kind/cluster.yaml
kubectl apply -f k8s/manifests/namespace.yaml,k8s/manifests/minio.yaml,k8s/manifests/redpanda.yaml,k8s/manifests/clickhouse.yaml
```

Подробности и оговорки — в [`day-to-day.md`](day-to-day.md).
