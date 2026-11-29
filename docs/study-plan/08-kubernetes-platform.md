# Фаза 08 — Kubernetes: платформа PolyLake

## Цель фазы

Развернуть (или уверенно разобрать) платформу на **Kubernetes (K8s)** локально через **kind** (Kubernetes in Docker): Pods/**Deployment** (деплой — контроллер без стабильных имён подов), **StatefulSet** (контроллер для stateful-приложений с стабильной идентичностью), Services/**Ingress** (вход — маршрутизация HTTP снаружи кластера), ConfigMap/Secret, **PVC** (PersistentVolumeClaim — заявка на постоянный том), **HPA** (Horizontal Pod Autoscaler — автомасштабирование подов), Jobs/**CronJob**, **RBAC** (Role-Based Access Control — роли и права в API K8s), NetworkPolicy, основы **Helm** (менеджер пакетов — chart и values); связать с ClickHouse и Iceberg **maintenance** (обслуживание озера).

## Почему эта фаза сейчас

Приоритет проекта: сначала глубина данных (CH → Iceberg), потом оркестрация. К фазе 08 ты понимаешь *что* деплоишь (CH, MinIO, Redpanda, compact jobs). Учить Helm до Pod/Service — путаница шаблонов с объектами. Compose из фазы 00 остаётся dev-стендом; K8s — путь «как в проде-like».

---

## Чеклист тем

- [ ] Docker → K8s мышление
- [ ] kind **bootstrap** (подъём локального кластера)
- [ ] Pod, Deployment, **probe** (проба — liveness/readiness health-check контейнера)
- [ ] StatefulSet + PVC для ClickHouse / Keeper
- [ ] Service, Ingress
- [ ] ConfigMap / Secret (+ обзор secrets management)
- [ ] HPA / resources
- [ ] Job / **CronJob** (задание по расписанию — compact Iceberg)
- [ ] RBAC, NetworkPolicy
- [ ] Helm **chart** (чарт — пакет шаблонов) / **values** (values — параметры chart) `polylake`
- [ ] Observability stubs, troubleshooting
- [ ] CI: GitHub Actions **smoke** (дымовая проверка в CI)
- [ ] Operators / Skaffold — обзор 🟡

---

## Точные файлы

### Документация

| Путь | Тема |
|------|------|
| [`docs/kubernetes/README.md`](../kubernetes/README.md) | Индекс |
| [`docs/kubernetes/docker-basics.md`](../kubernetes/docker-basics.md) | Docker → K8s |
| [`docs/kubernetes/kind-local.md`](../kubernetes/kind-local.md) | kind |
| [`docs/kubernetes/pods-deployments.md`](../kubernetes/pods-deployments.md) | Pods / Deployments |
| [`docs/kubernetes/statefulset.md`](../kubernetes/statefulset.md) | StatefulSet |
| [`docs/kubernetes/volumes-pvs.md`](../kubernetes/volumes-pvs.md) | Volumes / PVC |
| [`docs/kubernetes/services-ingress.md`](../kubernetes/services-ingress.md) | Service / Ingress |
| [`docs/kubernetes/configmaps-secrets.md`](../kubernetes/configmaps-secrets.md) | ConfigMap / Secret |
| [`docs/kubernetes/secrets-management.md`](../kubernetes/secrets-management.md) | SOPS/ESO обзор 🟡 |
| [`docs/kubernetes/probes.md`](../kubernetes/probes.md) | Probes |
| [`docs/kubernetes/hpa-resources.md`](../kubernetes/hpa-resources.md) | HPA |
| [`docs/kubernetes/jobs-cronjobs.md`](../kubernetes/jobs-cronjobs.md) | Jobs / CronJobs |
| [`docs/kubernetes/rbac.md`](../kubernetes/rbac.md) | RBAC |
| [`docs/kubernetes/networking.md`](../kubernetes/networking.md) | NetPol |
| [`docs/kubernetes/helm-basics.md`](../kubernetes/helm-basics.md) | Helm |
| [`docs/kubernetes/operators-pattern.md`](../kubernetes/operators-pattern.md) | Operators 🟡 |
| [`docs/kubernetes/observability.md`](../kubernetes/observability.md) | Metrics/logs 🟡 |
| [`docs/kubernetes/troubleshooting.md`](../kubernetes/troubleshooting.md) | Debug |
| [`docs/kubernetes/ci-github-actions.md`](../kubernetes/ci-github-actions.md) | CI |
| [`docs/kubernetes/skaffold.md`](../kubernetes/skaffold.md) | Skaffold 🟡 |

### Манифесты и Helm

| Путь | Тема |
|------|------|
| [`k8s/README.md`](../../k8s/README.md) | Обзор K8s-части |
| [`k8s/kind/README.md`](../../k8s/kind/README.md) | Как поднять kind |
| [`k8s/kind/cluster.yaml`](../../k8s/kind/cluster.yaml) | Конфиг кластера |
| [`k8s/manifests/namespace.yaml`](../../k8s/manifests/namespace.yaml) | **Namespace** (пространство имён — изоляция объектов K8s) |
| [`k8s/manifests/minio.yaml`](../../k8s/manifests/minio.yaml) | MinIO |
| [`k8s/manifests/redpanda.yaml`](../../k8s/manifests/redpanda.yaml) | Redpanda |
| [`k8s/manifests/clickhouse.yaml`](../../k8s/manifests/clickhouse.yaml) | ClickHouse Deployment-стиль |
| [`k8s/manifests/statefulset-clickhouse.yaml`](../../k8s/manifests/statefulset-clickhouse.yaml) | StatefulSet CH |
| [`k8s/manifests/configmap-clickhouse.yaml`](../../k8s/manifests/configmap-clickhouse.yaml) | ConfigMap |
| [`k8s/manifests/ingress.yaml`](../../k8s/manifests/ingress.yaml) | Ingress |
| [`k8s/manifests/hpa.yaml`](../../k8s/manifests/hpa.yaml) | HPA |
| [`k8s/manifests/cronjob-compact.yaml`](../../k8s/manifests/cronjob-compact.yaml) | Compact CronJob |
| [`k8s/manifests/rbac.yaml`](../../k8s/manifests/rbac.yaml) | RBAC |
| [`k8s/manifests/networkpolicy.yaml`](../../k8s/manifests/networkpolicy.yaml) | NetworkPolicy |
| [`k8s/manifests/monitoring/`](../../k8s/manifests/monitoring/) | Prometheus/Grafana/Loki stubs |
| [`k8s/helm/polylake/`](../../k8s/helm/polylake/) | **chart** (чарт) + **values** (параметры) + templates |
| [`.github/workflows/smoke.yml`](../../.github/workflows/smoke.yml) | CI smoke |

> **Важно:** не применяй одновременно конфликтующие Deployment и StatefulSet для ClickHouse без чтения README — см. предупреждение в PROJECT_MAP.

---

## Hands-on (практика)

### Упражнение A — kind up

1. Следуй `k8s/kind/README.md` + `kind-local.md`.
2. `kubectl get nodes` — узел Ready.
3. **Ответь:** чем kind отличается от «настоящего» облачного кластера для PVC?

### Упражнение B — Разбор манифестов (apply по возможности)

По порядку изучай (и при ресурсах — `kubectl apply -f`):

1. `namespace.yaml`
2. `minio.yaml`, `redpanda.yaml`
3. `configmap-clickhouse.yaml` + выбери **либо** `clickhouse.yaml`, **либо** `statefulset-clickhouse.yaml`
4. `ingress.yaml`, `hpa.yaml`, `cronjob-compact.yaml`, `rbac.yaml`, `networkpolicy.yaml`

Для каждого: **какой объект? зачем в PolyLake? какой домен затрагивает?**

### Упражнение C — StatefulSet vs Deployment

1. Статьи `statefulset.md`, `volumes-pvs.md`, `pods-deployments.md`.
2. **Ответь:** почему ClickHouse/Keeper ближе к StatefulSet? что с MinIO?
3. Probes: `probes.md` — liveness vs readiness для CH.

### Упражнение D — CronJob compact

1. `jobs-cronjobs.md` + `cronjob-compact.yaml`.
2. Свяжи с jobs фазы 07 (`compact_sensorgrid.py`).
3. **Ответь:** `concurrencyPolicy: Forbid` — что будет, если compact не успел до следующего schedule?

### Упражнение E — HPA и генераторы

1. `hpa.yaml` + `hpa-resources.md`.
2. **Сценарий:** flash-sale MarketPulse / storm SensorGrid — что масштабируется (consumers), что нет (single StatefulSet CH без шардов).

### Упражнение F — RBAC + NetworkPolicy

1. Разбери `rbac.yaml` и `networkpolicy.yaml`.
2. **Ответь:** кто может читать Secret? кто ходит к MinIO?

### Упражнение G — Helm

1. `helm-basics.md` + `k8s/helm/polylake/Chart.yaml`, `values.yaml`, `templates/`.
2. Сравни templates ingress/hpa/cronjob с «сырыми» манифестами.
3. Dry-run: `helm template` (если helm установлен).

### Упражнение H — Observability + CI + troubleshooting

1. Stubs в `monitoring/` + `observability.md`.
2. `.github/workflows/smoke.yml` + `ci-github-actions.md`.
3. Пройди чеклист `troubleshooting.md` (Pending PVC, ImagePullBackOff…).

---

## Продуктовые сценарии

| Домен | K8s-акцент |
|-------|------------|
| **TransitPulse** | Ingest Deployment + expire CronJob; NetPol вокруг PII |
| **MarketPulse** | HPA на click consumers при распродаже |
| **SensorGrid** | CronJob compact telemetry; PVC/MinIO доминируют по объёму |

См. таблицу в [`docs/kubernetes/README.md`](../kubernetes/README.md).

---

## Self-check / вопросы к интервью

1. Deployment vs StatefulSet для CH и MinIO.
2. emptyDir vs PVC vs hostPath — Keeper.
3. HPA: что масштабирует и чего не стоит.
4. Почему compact — CronJob с Forbid.
5. Probes для CH: что сломает traffic, что перезапустит контейнер.
6. Минимальный RBAC для job'а Spark/compact.
7. NetworkPolicy: MinIO только от нужных клиентов.
8. Helm: values vs templates; зачем chart `polylake`.
9. Типичный Pending PVC на kind.

---

## Exit criteria

- [ ] kind поднят **или** манифесты разобраны end-to-end с конспектом (если железо не тянет — честно отметь)
- [ ] Можешь объяснить каждый файл в `k8s/manifests/` одним предложением
- [ ] Связка CronJob ↔ Iceberg maintenance рассказана
- [ ] Helm chart структура понятна
- [ ] Чеклист K8s в INTERVIEW_CHECKLIST в основном отмечен

**Следующая фаза:** [`09-end-to-end-domains-interview.md`](09-end-to-end-domains-interview.md)
