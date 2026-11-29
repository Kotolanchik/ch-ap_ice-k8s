# Docker — основы для пути PolyLake → Kubernetes

**Docker** — платформа контейнеризации: приложение и зависимости упаковываются в **образ** (image), а **контейнер** (container) — это запущенный экземпляр образа с изолированными процессами и файловой системой.

PolyLake v1 стартует в **Docker Compose** (`compose/`); фаза 4 переносит те же роли (MinIO, ClickHouse, Redpanda) в **Kubernetes** (`k8s/`). Понимание Docker обязательно, чтобы объяснить, что меняется при оркестрации.

---

## Образ vs контейнер

| Понятие | Аналогия | В PolyLake |
|---------|----------|------------|
| **Dockerfile** | Рецепт сборки | `polylake/spark-jobs`, кастомный CH с конфигом |
| **Image** | Неизменяемый артефакт в registry | `clickhouse/clickhouse-server:24.8` |
| **Container** | Процесс из образа | Pod в K8s ≈ один или несколько контейнеров |

В манифестах K8s поле `image:` — тот же идентификатор, что в `docker run` / `compose`.

---

## Сеть и тома (Compose → K8s)

| Docker Compose | Kubernetes |
|----------------|------------|
| `ports:` | **Service** (стабильный DNS) (ClusterIP/NodePort), **Ingress** (входной HTTP(S)-трафик снаружи кластера) |
| `networks:` | Pod network + `Service` DNS |
| `volumes:` | `emptyDir` (том на время жизни pod), **PVC** (PersistentVolumeClaim — запрос постоянного тома) |
| `environment:` / `env_file` | `env`, `envFrom` (**ConfigMap** (несекретная конфигурация)/**Secret** (секрет — чувствительные данные)) |
| `depends_on:` | **не гарантия готовности** → **readinessProbe** (проба готовности), **initContainers** (init-контейнеры до основных) |

Пример: consumer **TransitPulse** в Compose ждёт `redpanda:9092`; в K8s тот же bootstrap, но готовность — через **readinessProbe** и DNS `redpanda.polylake.svc.cluster.local`.

---

## Сборка образов для доменов

Типовые образы PolyLake:

| Образ | Назначение | Домен |
|-------|------------|-------|
| `polylake/spark-jobs` | ingest / compact | TransitPulse, SensorGrid |
| upstream CH/MinIO/Redpanda | платформа | все три домена |
| генераторы событий | нагрузка | MarketPulse flash-sale, SensorGrid storm |

Минимальный Dockerfile-паттерн (Spark job):

```dockerfile
FROM eclipse-temurin:17-jre
COPY lakehouse/spark/jobs/ /jobs/
ENTRYPOINT ["python3"]
```

В CI образ пушится в registry; в K8s — `imagePullPolicy: IfNotPresent` на kind, `Always` в проде.

---

## Docker на ноутбуке и kind

**kind** (Kubernetes in Docker) поднимает «ноды» как контейнеры Docker. Схема:

1. Собрали образ локально: `docker build -t polylake/spark-jobs:0.1.0 .`
2. Загрузили в kind: `kind load docker-image polylake/spark-jobs:0.1.0`
3. Указали в Pod/Job `image: polylake/spark-jobs:0.1.0`

Без шага 2 кластер попытается тянуть из registry и упадёт в `ImagePullBackOff`.

---

## Полезные команды (отладка до kubectl)

```bash
docker ps -a
docker logs <container>
docker exec -it <container> bash
docker compose -f compose/docker-compose.yml ps
```

Сопоставление с K8s: `docker logs` ≈ `kubectl logs`; `docker exec` ≈ `kubectl exec`.

---

## Чеклист собеседования

1. Чем контейнер отличается от VM (общее ядро, cgroups/namespaces).
2. Почему `depends_on` в Compose не заменяет readiness в K8s.
3. Как доставить локальный образ в kind для **SensorGrid** compaction Job.
4. Где хранятся секреты MinIO: в Compose `.env` vs K8s `Secret` ([secrets-management.md](./secrets-management.md)).

См. также: [kind-local.md](./kind-local.md), [pods-deployments.md](./pods-deployments.md).