# Kubernetes в PolyLake — индекс (стиль «Инженерка»)

**Kubernetes (K8s — оркестратор контейнеров)** — деплой, сеть, тома и масштабирование сервисов. В PolyLake K8s описывает **платформу lakehouse (озёрный склад — таблицы на object storage + каталог)**: MinIO, ClickHouse (+ **ClickHouse Keeper** — координация реплик), Redpanda, **REST catalog** Iceberg (метаданные таблиц), задания Spark/Trino, генераторы нагрузки. Подход **local-first**: кластер **kind** (Kubernetes in Docker — локальный K8s в контейнерах Docker) → **manifest** (манифест — YAML-описание ресурса) в `k8s/manifests/` → **chart** (Helm-чарт — пакет шаблонов) `polylake`.

> **Сначала с нуля:** [`docs/architecture/kubernetes-internals.md`](../architecture/kubernetes-internals.md) — Pod / Deployment / Service / Ingress / StatefulSet / PVC и reconciliation loop.

**Практика и дерево файлов:** подробный разбор `kind/` → `manifests/` → `helm/polylake/`, глоссарий, workflow с нуля и когда что выбирать — в [`k8s/README.md`](../../k8s/README.md). Этот каталог `docs/kubernetes/` — теория по темам для интервью.

Связь с продуктами:

| Компонент K8s | TransitPulse | MarketPulse | SensorGrid |
|---------------|--------------|-------------|------------|
| **Deployment** (контроллер для stateless-реплик) — consumers | ingest trips | clicks/orders | telemetry |
| **CronJob** (задание по расписанию) | expire trips snapshots | finance compact | **compact telemetry** |
| **HPA** (Horizontal Pod Autoscaler — автомасштабирование подов по нагрузке) | генераторы пиков | flash-sale clicks | storm датчиков |
| **PVC** (PersistentVolumeClaim — запрос постоянного тома) | CH hot витрины | CH + MinIO | MinIO доминирует |
| **NetworkPolicy** (сетевые правила на уровне pod) | изоляция PII поездок | платежный контур | IoT VLAN-like |

---

## Темы → файлы

| # | Тема | Документ |
|---|------|----------|
| 1 | kind локально | [kind-local.md](./kind-local.md) |
| 2 | Pods / Deployments | [pods-deployments.md](./pods-deployments.md) |
| 3 | Services / Ingress | [services-ingress.md](./services-ingress.md) |
| 4 | ConfigMaps / Secrets | [configmaps-secrets.md](./configmaps-secrets.md) |
| 5 | Volumes / PVC | [volumes-pvs.md](./volumes-pvs.md) |
| 6 | HPA / resources | [hpa-resources.md](./hpa-resources.md) |
| 7 | Jobs / CronJobs | [jobs-cronjobs.md](./jobs-cronjobs.md) |
| 8 | RBAC | [rbac.md](./rbac.md) |
| 9 | Helm basics | [helm-basics.md](./helm-basics.md) |
| 10 | Operators | [operators-pattern.md](./operators-pattern.md) |
| 11 | Observability | [observability.md](./observability.md) |
| 12 | Networking / NetPol | [networking.md](./networking.md) |
| 13 | Troubleshooting | [troubleshooting.md](./troubleshooting.md) |
| 14 | Docker → K8s | [docker-basics.md](./docker-basics.md) |
| 15 | StatefulSet | [statefulset.md](./statefulset.md) |
| 16 | Probes (углублённо) | [probes.md](./probes.md) |
| 17 | Secrets management | [secrets-management.md](./secrets-management.md) |
| 18 | CI GitHub Actions | [ci-github-actions.md](./ci-github-actions.md) |
| 19 | Skaffold | [skaffold.md](./skaffold.md) |

---

## Артефакты

Подробный гид по дереву и командам: [`k8s/README.md`](../../k8s/README.md).

| Путь | Назначение |
|------|------------|
| `k8s/README.md` | Обзор: глоссарий, workflow, manifests vs Helm |
| `k8s/kind/` | Конфиг kind + [README](../../k8s/kind/README.md) |
| `k8s/manifests/` | Плоские YAML + [README](../../k8s/manifests/README.md) |
| `k8s/manifests/monitoring/` | Заглушки Prometheus / Grafana / Loki |
| `k8s/helm/polylake/` | Chart-каркас + [README](../../k8s/helm/polylake/README.md) |

Iceberg-слой документирован в [../iceberg/](../iceberg/).

---

## Чеклист собеседования

1. Зачем stateless **Deployment** vs **StatefulSet** для CH/MinIO.
2. Разница emptyDir / **PVC** (PersistentVolumeClaim — запрос постоянного тома) / hostPath в контексте Keeper.
3. Как **HPA** (Horizontal Pod Autoscaler — автомасштабирование подов по нагрузке) масштабирует Kafka consumers (и чего не масштабирует).
4. Почему compaction — **CronJob** (задание по расписанию) с `concurrencyPolicy: Forbid`.
5. Минимальный **RBAC** (Role-Based Access Control — ролевой доступ) для Spark operator.
6. **probe** (проверка живости/готовности пода): liveness vs readiness для CH.
7. **NetworkPolicy** (сетевые правила на уровне pod): MinIO только от catalog/CH/Spark.
8. Типичный Pending PVC на kind и как чинить.
