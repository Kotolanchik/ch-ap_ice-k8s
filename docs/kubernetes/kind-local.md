# kind: локальный кластер PolyLake

## Зачем kind

**kind** (Kubernetes in Docker — локальный K8s в контейнерах Docker) — быстрый local cluster для ноутбука: без облака, совместим с **manifest** (манифест — YAML-описание ресурса)/**Helm** (пакетный менеджер K8s), удобен для собесов и CI.

В PolyLake kind заменяет «прод Yandex Managed K8s» на этапе v1: те же **Deployment** (контроллер для stateless-реплик)/**PVC** (PersistentVolumeClaim — запрос постоянного тома)/**CronJob** (задание по расписанию), другой **StorageClass** (класс хранения — политика provisioner).

Артефакты: `k8s/kind/cluster.yaml` (hostPort), `k8s/kind/cluster-coexist.yaml` (без hostPort), `k8s/kind/README.md`.

### Port war: Compose vs kind

| Симптом | Причина | Лечение |
|---------|---------|---------|
| `kind create` / Docker: port is already allocated | `cluster.yaml` hostPort 9000/8123/9092 заняты Compose | `cluster-coexist.yaml` **или** `docker compose down` |
| `curl localhost:8123` ходит в Compose, а не в pod | coexist: hostPort нет — и это нормально | данные в Compose; K8s учите через `kubectl` |
| Хотите полный стек в kind | NodePort + hostPort нужны | остановите Compose, `cluster.yaml`, apply manifests |

Полная схема «full picture без войны портов»: [`k8s/kind/README.md`](../../k8s/kind/README.md).

---

## Типичная топология

Ресурсы обычно в **namespace** (пространство имён K8s):

```
kind control-plane
kind worker (optional)
  ├── namespace polylake
  │     MinIO, ClickHouse, Keeper, Redpanda
  │     iceberg-rest, trino (opt), spark jobs
  └── namespace polylake-gen
        generators TransitPulse / MarketPulse / SensorGrid
```

Рекомендуется **1 control-plane + 1–2 workers** и проброс портов для UI/SQL.

Пример фрагмента `cluster.yaml`:

```yaml
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: polylake
nodes:
  - role: control-plane
    extraPortMappings:
      - containerPort: 30090   # MinIO API NodePort
        hostPort: 9000
      - containerPort: 30123   # ClickHouse HTTP
        hostPort: 8123
      - containerPort: 30902   # Redpanda Kafka
        hostPort: 9092
  - role: worker
```

---

## Bootstrap (поток)

```bash
kind create cluster --config k8s/kind/cluster.yaml
kubectl apply -f k8s/manifests/namespace.yaml
kubectl apply -f k8s/manifests/minio.yaml
kubectl apply -f k8s/manifests/redpanda.yaml
kubectl apply -f k8s/manifests/clickhouse.yaml
# либо: helm upgrade --install polylake k8s/helm/polylake
```

Проверка:

```bash
kubectl get nodes
kubectl -n polylake get pods
kubectl -n polylake get pvc
```

---

## Storage на kind

По умолчанию часто `standard` / `local-path` provisioner.

- PVC для ClickHouse data и MinIO обязательны, если хотите переживать рестарты pod.
- emptyDir — только для эфемерных тестов (потеряете warehouse при рестарте).

См. [volumes-pvs.md](./volumes-pvs.md).

---

## Ограничения kind (говорить на собесе)

1. Не prod HA: один Docker host = SPOF.
2. Производительность disk/network ниже bare-metal/cloud SSD.
3. LoadBalancer обычно через NodePort/ingress port-map, не cloud LB.
4. Ресурсы: не пытайтесь поднять полный Spark cluster + CH + MinIO на 8GB RAM без урезания.

---

## Product tie-in

Поднимаете kind → генерируете SensorGrid телеметрию → Spark Job пишет Iceberg в MinIO → Trino/CH читают. Весь путь без облачного счёта — идеальный demo на собесе.

---

## Interview Q&A

**Q: kind vs minikube vs k3d?**  
A: Все local. kind удобен CI (Kubernetes-SIGs), k3d легче, minikube — классика с VM/драйверами.

**Q: Нужен ли Docker отдельно?**  
A: Да, kind запускает nodes как containers в Docker/Podman.
