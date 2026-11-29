# kind — локальный кластер PolyLake

**kind** (Kubernetes in Docker — локальный K8s в контейнерах Docker) поднимает полноценный **Kubernetes** (K8s — оркестратор контейнеров)-кластер внутри Docker-контейнеров на ноутбуке: без облака, Yandex Managed K8s и т.п. Конфиг кластера — [`cluster.yaml`](cluster.yaml); приложения кладутся отдельно (**manifest** (манифест — YAML-описание ресурса) в `../manifests/` или **Helm** (пакетный менеджер K8s)).

В PolyLake kind — «песочница» для фазы 4: те же manifest'ы, что пойдут в прод-кластер, но **StorageClass** (класс хранения — политика provisioner) и сеть — локальные.

---

## Зачем этот каталог

| Файл | Назначение |
|------|------------|
| `cluster.yaml` | Имя кластера `polylake`, 1 control-plane + 1 worker, **extraPortMappings** (**NodePort** (порт на узле кластера) → порты хоста) |
| `cluster-coexist.yaml` | То же без hostPort — когда Compose уже занимает `:9000`/`:8123`/`:9092` |
| `README.md` | Быстрый старт и порты |

**Control-plane** (узел control plane — API и планирование) — узел с API Kubernetes и control-plane компонентами.  
**Worker** (рабочий узел — запуск pod'ов) — узел для workload’ов (у нас label `polylake.role=workload`).  
**extraPortMappings** (доп. проброс портов) — проброс портов Docker-контейнера kind-ноды на `localhost`, чтобы с хоста ходить в MinIO/CH/Kafka как в Compose.

---

## Требования

- Docker Desktop / Docker Engine
- [kind](https://kind.sigs.k8s.io/)
- `kubectl`
- опционально: `helm` (для `k8s/helm/polylake`)

### Установка kind на Windows (если бинаря нет)

```powershell
winget install Kubernetes.kind
# или: choco install kind
# или бинарь с https://kind.sigs.k8s.io/docs/user/quick-start/#installation
kind version
```

`kubectl` часто уже есть с Docker Desktop (`kubectl.exe` в PATH).  
Если Compose уже поднят: используйте **`cluster-coexist.yaml`** (без hostPort).  
`cluster.yaml` — когда порты хоста свободны.

---

## Создание кластера

Из корня репозитория:

```powershell
# рядом с Compose HA:
kind create cluster --config k8s/kind/cluster-coexist.yaml

# или полный port-mapping (без Compose на тех же портах):
# kind create cluster --config k8s/kind/cluster.yaml

kubectl cluster-info --context kind-polylake
kubectl get nodes -o wide

# safe manifests (без тяжёлых Deployment, конфликтующих с Compose):
kubectl apply -f k8s/manifests/namespace.yaml
kubectl apply -f k8s/manifests/rbac.yaml,k8s/manifests/configmap-clickhouse.yaml,k8s/manifests/networkpolicy.yaml
```

Ожидание: контекст `kind-polylake`, два Ready-узла; namespaces `polylake` / `polylake-gen`.

Теория и ограничения kind: [`docs/kubernetes/kind-local.md`](../../docs/kubernetes/kind-local.md).

---

## Дальше: платформа

### Манифесты (основной путь)

```bash
kubectl apply -f k8s/manifests/namespace.yaml
kubectl apply -f k8s/manifests/minio.yaml
kubectl apply -f k8s/manifests/redpanda.yaml
kubectl apply -f k8s/manifests/clickhouse.yaml
```

Подробный порядок (**RBAC** (Role-Based Access Control — ролевой доступ), **CronJob** (задание по расписанию), **HPA** (Horizontal Pod Autoscaler — автомасштабирование подов по нагрузке), monitoring): [`../manifests/README.md`](../manifests/README.md) и [`../README.md`](../README.md).

### Helm (частичный **chart** (Helm-чарт — пакет шаблонов))

```bash
helm upgrade --install polylake k8s/helm/polylake \
  -n polylake --create-namespace
```

Chart **не** деплоит MinIO/ClickHouse/Redpanda — только **namespace** (пространство имён K8s) и опциональные CronJob/HPA/**Ingress** (входной HTTP(S)-трафик снаружи кластера). См. [`../helm/polylake/README.md`](../helm/polylake/README.md).

---

## Full picture без port war (Compose + kind рядом)

На учебном ноутбуке часто уже крутится **Docker Compose** HA (`:9000` MinIO, `:8123` CH, `:9092` Kafka).  
**kind** с `cluster.yaml` пробрасывает те же hostPort → Docker Desktop падает с «port already allocated».

| Режим | Конфиг | Когда |
|-------|--------|-------|
| **Сосуществование** | [`cluster-coexist.yaml`](cluster-coexist.yaml) | Compose уже на :9000/:8123/:9092. kind **без** hostPort. API: `kubectl --context kind-polylake`. Данные озера/CH — в Compose; kind — для манифестов/RBAC/NetPol/Helm. |
| **Full port-map** | [`cluster.yaml`](cluster.yaml) | Compose **остановлен** (`docker compose down`). Тогда NodePort → localhost как в таблице ниже. |
| **Только Compose** | — | Повседневный SQL/Iceberg/Spark/Trino без K8s. |
| **Только kind** | `cluster.yaml` + полный `kubectl apply -f k8s/manifests/` | Практика Deploy/StatefulSet/PVC без Compose. |

Рекомендуемый учебный день: **Compose HA + kind coexist** → не воюете за порты, оба контекста живы.

```powershell
# 1) Compose (уже up) — данные
docker compose -f compose/docker-compose.yml --profile ha ps

# 2) kind без hostPort
kind create cluster --config k8s/kind/cluster-coexist.yaml
kubectl --context kind-polylake apply -f k8s/manifests/namespace.yaml
kubectl --context kind-polylake apply -f k8s/manifests/rbac.yaml,k8s/manifests/configmap-clickhouse.yaml,k8s/manifests/networkpolicy.yaml

# 3) НЕ делайте рядом: kubectl apply minio.yaml/clickhouse.yaml с NodePort 30090→9000
#    — конфликт с Compose. Полный Deploy в kind: сначала compose down, потом cluster.yaml.
```

Теория: [`docs/kubernetes/kind-local.md`](../../docs/kubernetes/kind-local.md).

---

## Порты с хоста (только `cluster.yaml`)

Соответствие задано в `cluster.yaml` (`extraPortMappings`) и в **Service** (сервис — стабильный DNS) `type: NodePort` manifest'ов.  
**Не** используйте эту таблицу с `cluster-coexist.yaml` — там hostPort нет, localhost:9000 остаётся у Compose.

| Сервис | Host | NodePort в кластере |
|--------|------|---------------------|
| MinIO S3 API | 9000 | 30090 |
| MinIO Console | 9001 | 30091 |
| ClickHouse HTTP | 8123 | 30123 |
| ClickHouse native | **9009** (не 9000 — конфликт с MinIO) | 30900 |
| Redpanda Kafka | 9092 | 30902 |

Проверка после apply (режим full port-map):

```bash
kubectl -n polylake get svc
curl -s http://localhost:8123/ping
```

Если нужен **Ingress** (входной HTTP(S)-трафик снаружи кластера) по `*.polylake.local` — отдельно ставят **Ingress controller** (контроллер маршрутизации — часто nginx) и при необходимости дополняют port mappings; манифест: `../manifests/ingress.yaml`. В `cluster.yaml` сейчас заложены только NodePort’ы выше.

---

## Типичные проверки

```bash
kubectl get nodes
kubectl -n polylake get pods,pvc
kubectl describe node
```

**PVC** (PersistentVolumeClaim — запрос постоянного тома) в Pending — смотрите default StorageClass / provisioner на kind (`docs/kubernetes/volumes-pvs.md`, `troubleshooting.md`).

---

## Удаление

```bash
# только приложения
kubectl delete -f k8s/manifests/

# весь кластер (диски kind-нод тоже уйдут)
kind delete cluster --name polylake
```

---

## Связь с PolyLake

kind — **где** крутится локальный K8s. Сами объекты lakehouse (MinIO warehouse, ClickHouse, Redpanda Kafka API) описаны в `manifests/`. Compose (`compose/`) по-прежнему проще для повседневной разработки v1; kind — для практики K8s и интервью.
