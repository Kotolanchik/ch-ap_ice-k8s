# Kubernetes — PolyLake

Фаза 4: перенос платформы (MinIO, ClickHouse, Redpanda) из Docker Compose в локальный Kubernetes (**kind**). Compose остаётся primary для local-first v1; здесь — скелеты манифестов и Helm-чарт.

---

## Структура

```
k8s/
├── kind/
│   ├── cluster.yaml   # конфиг kind-кластера
│   └── README.md      # быстрый старт
├── manifests/         # сырые YAML-скелеты
│   ├── namespace.yaml
│   ├── minio.yaml
│   ├── clickhouse.yaml
│   └── redpanda.yaml
└── helm/polylake/     # chart-каркас (Chart.yaml, values, templates)
```

| Путь | Зачем |
|------|--------|
| `kind/` | Локальный кластер без облака |
| `manifests/` | Понятные «плоские» манифесты для разбора на интервью |
| `helm/polylake/` | Единый install/upgrade платформы в ns `polylake` |

Статус: **скелеты + docs** — не production-ready деплой.

---

## Как поднять

```bash
# 1. Кластер
kind create cluster --config k8s/kind/cluster.yaml

# 2. Namespace + манифесты
kubectl apply -f k8s/manifests/namespace.yaml
kubectl apply -f k8s/manifests/

# 3. Или через Helm
helm upgrade --install polylake k8s/helm/polylake -n polylake --create-namespace
```

Подробнее: [`kind/README.md`](kind/README.md).

---

## Связь с доменами

| Компонент | TransitPulse | MarketPulse | SensorGrid |
|-----------|--------------|-------------|------------|
| Deployments / consumers | ingest trips | orders/clicks | telemetry |
| CronJobs | expire snapshots | finance compact | compact telemetry |
| HPA | пики генераторов | flash-sale | storm датчиков |
| PVC | CH hot-витрины | CH + MinIO | MinIO доминирует |

---

## Документация

- Индекс K8s-тем: [`docs/kubernetes/README.md`](../docs/kubernetes/README.md)
- kind локально: [`docs/kubernetes/kind-local.md`](../docs/kubernetes/kind-local.md)
- Helm basics: [`docs/kubernetes/helm-basics.md`](../docs/kubernetes/helm-basics.md)
- Jobs / CronJobs: [`docs/kubernetes/jobs-cronjobs.md`](../docs/kubernetes/jobs-cronjobs.md)
- Карта репо: [`docs/PROJECT_MAP.md`](../docs/PROJECT_MAP.md)
- Чеклист: [`docs/INTERVIEW_CHECKLIST.md`](../docs/INTERVIEW_CHECKLIST.md)

Primary local stack по-прежнему: [`compose/`](../compose/) + [`scripts/bootstrap`](../scripts/).
