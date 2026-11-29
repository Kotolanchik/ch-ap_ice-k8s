# Kubernetes с нуля — ментальная модель

Если вы умеете `docker compose up`, но **Kubernetes (K8s — оркестратор контейнеров)** кажется «магией YAML» — этот файл для вас. Цель: устойчивая картина «что зачем», без необходимости сразу учить все API. Тематические статьи — в [`docs/kubernetes/`](../kubernetes/README.md); артефакты репо — в [`k8s/`](../../k8s/README.md).

В PolyLake K8s — **отдельный учебный трек** (после Compose): тот же стек (MinIO, Redpanda, ClickHouse, …) описывается манифестами / Helm и гоняется в **kind** (Kubernetes IN Docker — локальный кластер в контейнерах Docker).

---

## 1. Какую проблему решает K8s

Один контейнер на ноутбуке — просто. В проде нужны:

- много копий сервиса (реплики);
- перезапуск упавших;
- выкатки без ручного SSH;
- сервис discovery (кто где слушает);
- диски, секреты, лимиты CPU/RAM;
- масштабирование по нагрузке.

**K8s** берёт на себя **orchestration** (оркестрация — автоматический запуск, размещение и жизненный цикл контейнеров) по **declarative** (декларативному) описанию: вы пишете *желаемое состояние*, система сама стремится к нему.

Compose = «подними эти контейнеры здесь».  
K8s = «вот желаемое: 3 реплики API, диск для БД, сервис на порту 80 — держи так всегда».

```mermaid
flowchart LR
  You["Вы: YAML / Helm\ndesired state"] --> API["API Server"]
  API --> Ctrl["Controllers"]
  Ctrl --> Nodes["Worker nodes\nзапускают Pod'ы"]
  Nodes -->|"факт ≠ желание"| Ctrl
```

---

## 2. Кластер = control plane + workers

| Часть | Простыми словами | Типичные компоненты |
|-------|------------------|---------------------|
| **Control plane** (плоскость управления) | «мозг»: принимает YAML, хранит состояние, решает *куда* поставить Pod | API Server, **etcd** (хранилище состояния кластера), scheduler, controller-manager |
| **Workers** (рабочие узлы) | машины, где реально крутятся контейнеры | **kubelet** (агент на узле), container runtime, kube-proxy |

В **kind** control plane и workers — это Docker-контейнеры, притворяющиеся узлами. Снаружи вы всё равно говорите `kubectl` → API.

---

## 3. Базовые объекты: зачем каждый

Запомните цепочку: **Pod** бежит → **контроллер** держит нужное число Pod → **Service** даёт стабильный доступ → снаружи иногда **Ingress**.

### Pod (под — минимальная единица запуска)

Один или несколько контейнеров, которые всегда стартуют вместе на одном узле (shared network namespace). **Вы почти никогда не создаёте «голый» Pod вручную надолго** — его создаёт Deployment / StatefulSet / Job.

Аналогия: один «логический процесс» платформы (например, один инстанс MinIO).

### Deployment (деплоймент — контроллер для stateless-реплик)

«Хочу N одинаковых копий этого образа». Умеет rolling update, откат. Подходит для **stateless** (без своего постоянного диска): consumers, API, UI.

### StatefulSet (стейтфулсет — контроллер для stateful с стабильной идентичностью)

Для штук с **именем + своим диском**: ClickHouse, Keeper, часто MinIO/Kafka-подобные системы. Pod `ch-0`, `ch-1` не взаимозаменяемы как у Deployment.

### Service (сервис — стабильная точка доступа к набору Pod)

Pod пересоздаётся → IP меняется. Service даёт **постоянное имя/VIP** и балансирует на готовые Pod (по labels). Типы: ClusterIP (внутри кластера), NodePort, LoadBalancer.

### Ingress (входной HTTP(S)-трафик снаружи кластера)

Правила хоста/пути → какой Service. Нужен **Ingress controller** (например nginx). Не заменяет Service — стоит *перед* ним для HTTP.

### PVC (PersistentVolumeClaim — запрос постоянного тома)

«Дайте мне 20Gi диск». Кластер находит/создаёт **PV** (PersistentVolume — том). Без PVC данные ClickHouse/MinIO пропадут вместе с Pod.

```mermaid
flowchart TB
  subgraph Desired["Вы описываете"]
    Dep[Deployment / StatefulSet]
    Svc[Service]
    Ing[Ingress]
    Pvc[PVC]
  end
  Dep --> Pod[Pod + container]
  Pvc --> Pod
  Svc --> Pod
  Ing --> Svc
```

Кратко ещё: **ConfigMap** / **Secret** (конфиг и секреты), **Job** / **CronJob** (разовые и по расписанию задания — compaction, expire), **HPA** (Horizontal Pod Autoscaler — автомасштабирование подов по нагрузке), **Namespace** (пространство имён — изоляция имён ресурсов; в PolyLake часто `polylake`).

---

## 4. Desired state и reconciliation loop — почему «Declarative»

1. Вы: `replicas: 3` в Deployment.
2. Control plane запоминает желание в etcd.
3. **Controller** (контроллер — цикл согласования) смотрит: сейчас 2 Pod → создать ещё 1; сейчас 4 → удалить лишний; Pod умер → поднять новый.

Этот цикл называют **reconciliation** (согласование — бесконечно подтягивать факт к желанию).

**Declarative** значит: вы не пишете скрипт «ssh → docker run → if fail retry». Вы описываете *итог*; K8s повторяет шаги сам. Императивно (`kubectl run` разово) можно, но в проде и в этом репо источник истины — YAML / Helm values.

**Probe** (проверка живости/готовности): liveness / readiness говорят kubelet, когда перезапускать контейнер и когда слать на него трафик через Service. См. [`probes.md`](../kubernetes/probes.md).

---

## 5. Как PolyLake использует kind / manifests / Helm

| Слой | Путь | Роль |
|------|------|------|
| Локальный кластер | [`k8s/kind/`](../../k8s/kind/) | `kind create cluster` — K8s на ноутбуке |
| Плоские YAML | [`k8s/manifests/`](../../k8s/manifests/) | Namespace, MinIO, Redpanda, CH StatefulSet, Ingress, HPA, CronJob… — учиться `kubectl apply` |
| Упаковка | [`k8s/helm/polylake/`](../../k8s/helm/polylake/) | **chart** (Helm-чарт — пакет шаблонов) + **values** (параметры чарта) |

Compose (`compose/`) и kind **не обязаны** жить одновременно на одних host-портах — см. предупреждения в [`START_HERE.md`](../../START_HERE.md). Теория по темам: [`docs/kubernetes/README.md`](../kubernetes/README.md). Практика workflow: [`k8s/README.md`](../../k8s/README.md).

---

## 6. Что трогаете вы vs что делает K8s сам

| Делаете вы (day-to-day учебы) | Делает K8s автоматически |
|------------------------------|---------------------------|
| Пишете/правите manifest или Helm values | Размещает Pod на узле (scheduling) |
| `kubectl apply` / `helm upgrade` | Перезапускает упавшие контейнеры |
| Смотрите `kubectl get/describe/logs` | Держит число реплик (Deployment) |
| Задаёте requests/limits, PVC size | Монтирует тома, выдаёт DNS имени Service |
| Настраиваете HPA / Ingress rules | Масштабирует по метрикам (если HPA есть); шлёт трафик на ready Pod |
| Разруливаете конфликты портов с Compose | Reconciliation loop 24/7 |

**Не путать:** K8s **не** заменяет понимание ClickHouse merges или Iceberg **compaction** (компактация — объединение мелких файлов) — он только *где и как крутятся* процессы (и CronJob может *запускать* **maintenance** — обслуживание озера).

---

## Типичный путь новичка в этом репо

1. Прочитать этот файл + [`docker-basics.md`](../kubernetes/docker-basics.md).
2. [`pods-deployments.md`](../kubernetes/pods-deployments.md) → [`services-ingress.md`](../kubernetes/services-ingress.md) → [`volumes-pvs.md`](../kubernetes/volumes-pvs.md) → [`statefulset.md`](../kubernetes/statefulset.md).
3. Поднять kind по [`kind-local.md`](../kubernetes/kind-local.md) / [`k8s/kind/README.md`](../../k8s/kind/README.md).
4. `kubectl apply -f k8s/manifests/namespace.yaml`, дальше — по README манифестов (не apply «всё подряд» параллельно с Compose без нужды).

---

## Шпаргалка на интервью (5 тезисов)

1. K8s — **оркестратор**: желаемое состояние контейнеров, не «ещё один docker run».
2. Кластер = **control plane** (мозг) + **workers** (где бегут Pod).
3. **Pod** — атомарный запуск; **Deployment** — stateless реплики; **StatefulSet + PVC** — stateful с диском и именем.
4. **Service** стабилизирует доступ; **Ingress** — HTTP вход снаружи.
5. **Declarative + reconciliation**: вы описали итог, контроллеры бесконечно чинят расхождения.

## Куда дальше

- Индекс тем: [`../kubernetes/README.md`](../kubernetes/README.md)
- Дерево `k8s/`: [`../../k8s/README.md`](../../k8s/README.md)
- Карта платформы: [`overview.md`](./overview.md)
