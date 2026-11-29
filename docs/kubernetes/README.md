# Kubernetes в PolyLake — индекс (стиль «Инженерка»)

**Kubernetes (K8s)** — оркестратор контейнеров: деплой, сеть, тома и масштабирование сервисов. В PolyLake K8s описывает **платформу lakehouse**: MinIO, ClickHouse (+ **ClickHouse Keeper** — координация реплик), Redpanda, **REST catalog** Iceberg (метаданные таблиц), задания Spark/Trino, генераторы нагрузки. Подход **local-first**: кластер **kind** (Kubernetes in Docker) → манифесты в `k8s/manifests/` → Helm chart `polylake`.

Связь с продуктами:

| Компонент K8s | TransitPulse | MarketPulse | SensorGrid |
|---------------|--------------|-------------|------------|
| Deployments consumers | ingest trips | clicks/orders | telemetry |
| CronJobs | expire trips snapshots | finance compact | **compact telemetry** |
| HPA | генераторы пиков | flash-sale clicks | storm датчиков |
| PVC | CH hot витрины | CH + MinIO | MinIO доминирует |
| NetworkPolicy | изоляция PII поездок | платежный контур | IoT VLAN-like |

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

| Путь | Назначение |
|------|------------|
| `k8s/kind/cluster.yaml` | Конфиг kind-кластера |
| `k8s/kind/README.md` | Как поднять |
| `k8s/manifests/` | Skeleton: платформа + ingress, hpa, netpol, rbac, cronjob, monitoring |
| `k8s/manifests/monitoring/` | Заглушки Prometheus / Grafana / Loki |
| `k8s/helm/polylake/` | Chart-каркас платформы (+ ingress/hpa/cronjob templates) |

Iceberg-слой документирован в [../iceberg/](../iceberg/).

---

## Чеклист собеседования

1. Зачем Stateless Deployment vs StatefulSet для CH/MinIO.
2. Разница emptyDir / PVC / hostPath в контексте Keeper.
3. Как HPA масштабирует Kafka consumers (и чего не масштабирует).
4. Почему compaction — CronJob с `concurrencyPolicy: Forbid`.
5. Минимальный RBAC для Spark operator.
6. Probes: liveness vs readiness для CH.
7. NetworkPolicy: MinIO только от catalog/CH/Spark.
8. Типичный Pending PVC на kind и как чинить.
