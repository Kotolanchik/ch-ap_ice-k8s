# Kubernetes — PolyLake

**Kubernetes** (K8s — оркестратор контейнеров) — запускает приложения в **Pod** (под — минимальная единица запуска), следит за здоровьем, даёт сеть и диски, масштабирует и обновляет без ручного SSH.

Эта папка — **фаза 4** PolyLake: перенос платформы lakehouse (**MinIO**, **ClickHouse**, **Redpanda**) из Docker Compose в **локальный** Kubernetes. Compose остаётся primary для local-first v1; здесь — учебные скелеты **manifest** (манифест — YAML-описание ресурса) и каркас **chart** (Helm-чарт — пакет шаблонов).

**Статус:** скелеты + docs — **не** production-ready. Образы вроде `polylake/spark-jobs` / `polylake/event-generator` в манифестах — заглушки для разбора на интервью; части объектов (**Ingress** (входной HTTP(S)-трафик снаружи кластера)→Trino, **HPA** (Horizontal Pod Autoscaler — автомасштабирование подов по нагрузке)→consumer) ссылаются на сервисы, которых в репо ещё нет.

---

## Глоссарий

| Термин | Что это |
|--------|---------|
| **Kubernetes (K8s)** | Оркестратор контейнеров: Pod, Service, volume, масштабирование. |
| **kind** (Kubernetes IN Docker) | Локальный K8s-кластер из Docker-контейнеров, без облака. |
| **kubectl** | CLI к API Kubernetes (`apply`, `get`, `logs`, …). |
| **manifest** (манифест — YAML-описание ресурса) | YAML с описанием объекта K8s (Namespace, Deployment, …). |
| **namespace** (пространство имён — логический отсек в кластере) | Отсек имён (`polylake`, `polylake-gen`, `polylake-monitoring`). |
| **Pod** (под — минимальная единица запуска) | Один/несколько контейнеров. |
| **Deployment** (контроллер для stateless-реплик) | Реплики, rolling update. |
| **StatefulSet** (контроллер для stateful с стабильной идентичностью) | БД, брокеры: стабильные имена, часто свой диск. |
| **Service** (сервис — стабильный DNS/endpoint к pod’ам) | Доступ внутри кластера. |
| **NodePort** | Тип Service: порт на узле → доступ с хоста (основной путь в kind). |
| **Ingress** (входной HTTP(S)-трафик снаружи кластера) | Маршрутизация по hostname/path; нужен Ingress Controller. |
| **Secret** (секрет — чувствительные данные) | Пароли, ключи → env или файл в pod. |
| **ConfigMap** (карта конфигурации без секретов) | XML, URI catalog, scrape-config. |
| **PVC** (PersistentVolumeClaim — запрос постоянного тома) | Переживает рестарт pod. |
| **PV** (PersistentVolume — сам том) | На kind обычно создаётся dynamic provisioner’ом. |
| **HPA** (Horizontal Pod Autoscaler — автомасштабирование подов по нагрузке) | По CPU/метрикам (нужен metrics-server). |
| **NetworkPolicy** (сетевая политика — firewall между pod’ами) | Нужен CNI с поддержкой NetPol. |
| **RBAC** (Role-Based Access Control — ролевой доступ к API) | ServiceAccount + Role + RoleBinding. |
| **CronJob** (задание по расписанию) | Job’ы compaction / expire snapshots. |
| **Helm** (пакетный менеджер K8s) | Шаблоны + `values.yaml` → `install`/`upgrade`. |
| **chart** (Helm-чарт — пакет шаблонов) / **release** (установленный экземпляр) | Пакет Helm / экземпляр в кластере. |
| **values** (параметры чарта) | Переопределения в `values.yaml`. |

Компоненты PolyLake в этих YAML:

- **MinIO** — S3-совместимое object storage (**warehouse** — склад данных / бакет озера Iceberg).
- **ClickHouse** — аналитическая СУБД (hot-витрины).
- **Redpanda** — брокер с Kafka API (шина доменов).
- **Iceberg** — таблицы поверх S3; REST **catalog** (каталог метаданных) в манифестах пока только как ConfigMap URI, без Deployment catalog.

---

## Структура (как на диске)

```
k8s/
├── README.md
├── kind/
│   ├── cluster.yaml          # конфиг kind-кластера polylake + port mappings
│   └── README.md
├── manifests/
│   ├── README.md
│   ├── namespace.yaml        # polylake + polylake-gen
│   ├── minio.yaml
│   ├── clickhouse.yaml       # монолит CH (ConfigMap+PVC+STS+Service)
│   ├── configmap-clickhouse.yaml   # альтернатива: отдельные ConfigMap (+ iceberg-catalog)
│   ├── statefulset-clickhouse.yaml # альтернатива: STS clickhouse-ss + headless/NodePort
│   ├── redpanda.yaml
│   ├── ingress.yaml          # учебный Ingress (нужен controller; Trino — заглушка)
│   ├── hpa.yaml              # HPA + stub Deployment generator
│   ├── networkpolicy.yaml
│   ├── rbac.yaml
│   ├── cronjob-compact.yaml
│   └── monitoring/
│       ├── monitoring.yaml   # ns + Prometheus stub
│       ├── grafana.yaml
│       └── loki.yaml
└── helm/polylake/
    ├── README.md
    ├── Chart.yaml
    ├── values.yaml
    └── templates/
        ├── _helpers.tpl
        ├── namespace.yaml
        ├── cronjob-compact.yaml
        ├── hpa.yaml
        └── ingress.yaml
        # нет templates для MinIO / ClickHouse / Redpanda — см. manifests/
```

| Путь | Роль |
|------|------|
| `kind/` | **Кластер** — где крутится всё. |
| `manifests/` | **Плоский YAML** — учёба, интервью, основной способ apply сейчас. |
| `helm/polylake/` | **Упаковка** install/upgrade; пока namespaces + опциональные CronJob/HPA/Ingress. |

---

## Связь слоёв

```
kind/ (кластер + проброс портов)
        │
        ▼
   manifests/  ◄────►  helm/polylake/
   (полный разбор)      (единый upgrade; workload’ы платформы ещё в manifests)
        │
        ▼
   ns polylake          — MinIO, ClickHouse, Redpanda, RBAC, CronJob, NetPol, Ingress
   ns polylake-gen      — генераторы / HPA (скелет)
   ns polylake-monitoring — Prometheus / Grafana / Loki stubs
```

1. Сначала **kind** — иначе `kubectl`/`helm` некуда применять.
2. Затем **workload’ы**: для платформы сейчас — **manifests**; Helm дополняет/заменяет namespaces и опциональные куски.
3. **Compose** (`compose/`) — primary local stack v1; K8s — параллельный трек.

---

## Manifests vs Helm — когда что

| | `manifests/` | `helm/polylake/` |
|--|--------------|------------------|
| Цель | Видеть каждый объект, править по файлу, разбор на собесе | Один `upgrade --install`, параметры в `values.yaml` |
| Платформа (MinIO/CH/Redpanda) | **Есть** | **Нет templates** — только values-заготовка |
| CronJob / HPA / Ingress | Есть как плоский YAML | Есть как шаблоны (вкл/выкл через values) |
| Сейчас рекомендуем | **Основной путь** поднять сервисы | Изучать chart; для полного стека всё равно apply manifests |

---

## Workflow: с нуля до running

Из **корня репозитория**. Нужны: Docker, [kind](https://kind.sigs.k8s.io/), `kubectl`; для Helm — ещё `helm`.

### 1. Кластер

```bash
kind create cluster --config k8s/kind/cluster.yaml
kubectl cluster-info --context kind-polylake
kubectl get nodes
```

### 2. Базовая платформа (манифесты)

```bash
kubectl apply -f k8s/manifests/namespace.yaml
kubectl apply -f k8s/manifests/minio.yaml
kubectl apply -f k8s/manifests/redpanda.yaml
kubectl apply -f k8s/manifests/clickhouse.yaml
```

**ClickHouse — не дублировать:** либо монолит `clickhouse.yaml`, либо пара `configmap-clickhouse.yaml` + `statefulset-clickhouse.yaml`. Не оба варианта сразу (разные имена объектов, но конфликт по смыслу и ресурсам).

### 3. Учебный порядок «всего остального» (по желанию)

```bash
kubectl apply -f k8s/manifests/configmap-clickhouse.yaml   # если идёте по split-пути CH
kubectl apply -f k8s/manifests/rbac.yaml
kubectl apply -f k8s/manifests/cronjob-compact.yaml        # нужен rbac + образы-заглушки
kubectl apply -f k8s/manifests/networkpolicy.yaml          # эффект только с NetPol-capable CNI
kubectl apply -f k8s/manifests/hpa.yaml                    # нужен metrics-server; образ generator — stub
# kubectl apply -f k8s/manifests/ingress.yaml              # только после Ingress Controller
# kubectl apply -f k8s/manifests/monitoring/                 # опционально observability stubs
```

Или «всё сразу» (осторожно с двумя вариантами CH и отсутствующими образами/controller’ами):

```bash
kubectl apply -f k8s/manifests/
```

### 4. Helm (частичный)

```bash
helm upgrade --install polylake k8s/helm/polylake \
  -n polylake --create-namespace
```

Сейчас chart создаёт namespaces и (если включено в values) CronJob / HPA / Ingress. **MinIO, ClickHouse, Redpanda через Helm не ставятся** — применяйте manifests.

### 5. Проверка и доступ с хоста

```bash
kubectl -n polylake get pods,svc,pvc
```

| Сервис | Хост | NodePort |
|--------|------|----------|
| MinIO API | `localhost:9000` | 30090 |
| MinIO Console | `localhost:9001` | 30091 |
| ClickHouse HTTP | `localhost:8123` | 30123 |
| ClickHouse native | `localhost:9009` | 30900 |
| Redpanda Kafka | `localhost:9092` | 30902 |

MinIO local: `minioadmin` / `minioadmin`.

### 6. Удаление

```bash
kubectl delete -f k8s/manifests/
kind delete cluster --name polylake
```

---

## Кратко по каталогам

### `kind/`

Конфиг локального кластера `polylake` (control-plane + worker) и **extraPortMappings** NodePort→host. Без облака.

→ [`kind/README.md`](kind/README.md)

### `manifests/`

Плоские YAML: платформа + RBAC, CronJob, NetPol, HPA, Ingress, monitoring stubs. Лучший материал для интервью.

→ [`manifests/README.md`](manifests/README.md)

### `helm/polylake/`

Chart-каркас: values под laptop/kind, templates namespaces + опциональные CronJob/HPA/Ingress. Workload-шаблоны платформы — TODO (брать из manifests).

→ [`helm/polylake/README.md`](helm/polylake/README.md)

---

## Домены продукта

| Компонент K8s | TransitPulse | MarketPulse | SensorGrid |
|---------------|--------------|-------------|------------|
| Deployments / consumers | ingest trips | orders/clicks | telemetry |
| CronJobs (скелет) | expire snapshots | — | compact telemetry |
| HPA (скелет) | — | clicks consumer* | generator |
| PVC | CH hot | CH + MinIO | MinIO доминирует |
| NetworkPolicy | изоляция PII | — | — |

\* HPA ссылается на Deployment `marketpulse-clicks-consumer`, которого в `manifests/` пока нет — объект для разбора паттерна.

---

## Документация

Теория: [`docs/kubernetes/README.md`](../docs/kubernetes/README.md) (указатель на эту папку и темы kind, Helm, PVC, HPA, Jobs, …).

Карта репо: [`docs/PROJECT_MAP.md`](../docs/PROJECT_MAP.md) · Чеклист: [`docs/INTERVIEW_CHECKLIST.md`](../docs/INTERVIEW_CHECKLIST.md)

**Primary local stack:** [`compose/`](../compose/) + [`scripts/bootstrap`](../scripts/).
