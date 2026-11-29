# manifests/ — плоские YAML PolyLake

**manifest** (манифест — YAML-описание ресурса) — файл с объектами **Kubernetes** (K8s — оркестратор контейнеров). Здесь они «плоские»: без Helm-шаблонов, каждый ресурс читается целиком. Удобно для учёбы и разбора на интервью.

**Namespace** (пространство имён): **`polylake`** (платформа), **`polylake-gen`** (генераторы), **`polylake-monitoring`** (observability stubs — заглушки наблюдаемости).

**Статус:** учебные скелеты. Часть ссылается на образы/сервисы, которых в репо ещё нет (`polylake/spark-jobs`, `trino`, **Deployment** consumer’а для **HPA** (Horizontal Pod Autoscaler — автомасштабирование подов по нагрузке)).

---

## Когда использовать

- Поднять MinIO / ClickHouse / Redpanda в kind **сейчас** (основной путь).
- Разобрать **Secret** (секрет — чувствительные данные) → **PVC** (PersistentVolumeClaim — запрос постоянного тома) → **Deployment** (контроллер для stateless-реплик)/StatefulSet → **Service** (стабильный DNS), **probe** (проверка живости/готовности пода), labels.
- Показать на собесе **Ingress** (входной HTTP(S)-трафик), HPA, **NetworkPolicy** (сетевая политика), **RBAC** (Role-Based Access Control — ролевой доступ), **CronJob** (задание по расписанию) на реальных файлах.

Для единого `install/upgrade` смотрите [`../helm/polylake/`](../helm/polylake/) — но workload’ы платформы пока живут **здесь**.

---

## Файлы и объекты

### Платформа (нужна для «running» lakehouse-скелета)

| Файл | Объекты | Зачем в PolyLake |
|------|---------|------------------|
| `namespace.yaml` | 2× **Namespace** | `polylake`, `polylake-gen` |
| `minio.yaml` | **Secret**, **PVC**, **Deployment**, **Service** (NodePort) | S3 **warehouse** (склад данных — бакет/префикс озера) под Iceberg |
| `clickhouse.yaml` | **ConfigMap**, **PVC**, **StatefulSet**, **Service** (NodePort) | Монолитный single-node CH |
| `redpanda.yaml` | **PVC**, **StatefulSet**, **Service**, **ConfigMap** топиков | Kafka API / event bus |

### Альтернатива ClickHouse (split)

| Файл | Объекты | Примечание |
|------|---------|------------|
| `configmap-clickhouse.yaml` | ConfigMap `clickhouse-config` (+ domains), ConfigMap `iceberg-catalog` | URI catalog / warehouse / S3 endpoint |
| `statefulset-clickhouse.yaml` | PVC, StatefulSet `clickhouse-ss`, headless Service, NodePort Service | Другие имена/порты (30124/30901) |

**Не применяйте одновременно** `clickhouse.yaml` и пару split-файлов — два демо-варианта одного сервиса.

### Паттерны платформы / безопасности / jobs

| Файл | Объекты | Зависимости / честность |
|------|---------|-------------------------|
| `rbac.yaml` | **ServiceAccount**, **Role**, **RoleBinding** | Spark / compaction — минимальный RBAC |
| `cronjob-compact.yaml` | 2× **CronJob** | Нужны SA из rbac, Secret MinIO, ConfigMap `iceberg-catalog`; образ `polylake/spark-jobs` — stub |
| `networkpolicy.yaml` | **NetworkPolicy** | Эффект только если CNI поддерживает NetPol; labels `tier`/`app` |
| `hpa.yaml` | ConfigMap, stub **Deployment** generator, 2× **HPA** | Нужен **metrics-server**; второй HPA целится в несуществующий `marketpulse-clicks-consumer` |
| `ingress.yaml` | 2× **Ingress** | Нужен Ingress Controller (`ingressClassName: nginx`); бэкенд `trino` — заглушка |

### Observability stubs

| Файл | Объекты |
|------|---------|
| `monitoring/monitoring.yaml` | Namespace `polylake-monitoring`, scrape ConfigMap, Prometheus Deployment + NodePort 30930 |
| `monitoring/grafana.yaml` | Datasources ConfigMap, Grafana Deployment + NodePort 30300 (пароль admin: `polylake`) |
| `monitoring/loki.yaml` | Loki ConfigMap + Deployment + Service (логи; `emptyDir`) |

Порты monitoring **не** проброшены в `kind/cluster.yaml` — с хоста NodePort доступен через IP kind-ноды или доп. mapping.

---

## Как применять (пошагово)

Сначала кластер: [`../kind/README.md`](../kind/README.md).

```bash
# 1. Namespaces
kubectl apply -f k8s/manifests/namespace.yaml

# 2. Платформа
kubectl apply -f k8s/manifests/minio.yaml
kubectl apply -f k8s/manifests/redpanda.yaml
kubectl apply -f k8s/manifests/clickhouse.yaml
# ИЛИ split:
# kubectl apply -f k8s/manifests/configmap-clickhouse.yaml
# kubectl apply -f k8s/manifests/statefulset-clickhouse.yaml

# 3. RBAC → jobs
kubectl apply -f k8s/manifests/rbac.yaml
kubectl apply -f k8s/manifests/cronjob-compact.yaml

# 4. Опционально
kubectl apply -f k8s/manifests/networkpolicy.yaml
kubectl apply -f k8s/manifests/hpa.yaml
# kubectl apply -f k8s/manifests/ingress.yaml
# kubectl apply -f k8s/manifests/monitoring/
```

Проверка:

```bash
kubectl -n polylake get pods,svc,pvc,cronjob,sa
kubectl -n polylake-gen get deploy,hpa
```

Удаление:

```bash
kubectl delete -f k8s/manifests/
```

---

## Ключевые объекты — коротко «зачем»

- **Deployment (MinIO)** — stateless с одним репликой + PVC; Secret для root user/password; readiness/liveness на `/minio/health/*`.
- **StatefulSet (ClickHouse, Redpanda)** — стабильное имя сервиса, постоянные данные; у CH — probes на `/ping`.
- **Service NodePort** — доступ с хоста через mappings kind (см. таблицу в [`../kind/README.md`](../kind/README.md)).
- **PVC** — данные warehouse/БД/брокера переживают рестарт pod (не `emptyDir`).
- **CronJob** — расписание Iceberg compaction / expire; `concurrencyPolicy: Forbid` — не запускать второй job, пока первый не закончился.
- **HPA** — масштабирует **число pod’ов** целевого Deployment по CPU; не масштабирует «вглубь» один JVM и не заменяет Kafka consumer group rebalance-дизайн.
- **Ingress** — L7-вход по host; на kind обычно дополняет, а не заменяет NodePort для Kafka/native CH.
- **NetworkPolicy** — кто может стучаться в MinIO/CH/Redpanda (учебная изоляция PII / lake-reader).
- **RBAC** — минимальные права Spark/compaction без cluster-admin.

Документы по темам: [`docs/kubernetes/`](../../docs/kubernetes/README.md).

---

## Связь с Helm

Те же идеи частично продублированы в `helm/polylake/templates/` (namespace, cronjob, hpa, ingress) с флагами в `values.yaml`. Полный перенос MinIO/CH/Redpanda в chart **ещё не сделан** — источник истины для платформы: этот каталог.
