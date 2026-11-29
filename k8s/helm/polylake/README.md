# Helm chart `polylake`

**Helm** (пакетный менеджер K8s) — вместо десятков ручных `kubectl apply` описываете **chart** (Helm-чарт — пакет шаблонов YAML + **values** (параметры чарта)) и ставите **release** (установленный экземпляр chart в кластере) одной командой `helm upgrade --install`.

Этот chart — каркас платформы PolyLake для профиля **laptop / kind**. Он **не** заменяет Docker Compose как primary local stack v1 и **пока не** содержит шаблонов Deployment/StatefulSet для MinIO, ClickHouse и Redpanda.

---

## Что есть на диске

| Путь | Назначение |
|------|------------|
| `Chart.yaml` | Метаданные chart: имя `polylake`, version `0.1.0`, описание **lakehouse** (озёрный склад) |
| `values.yaml` | Профиль kind: **namespace** (пространства имён), образы/ports MinIO·CH·Redpanda (для будущего), флаги доменов, **compaction** (компактация), **ingress**, **hpa**, iceberg URI |
| `templates/_helpers.tpl` | Именованные шаблоны: `polylake.name`, `fullname`, `labels`, `selectorLabels` |
| `templates/namespace.yaml` | Namespace `polylake` + `polylake-gen` |
| `templates/cronjob-compact.yaml` | **CronJob** (задание по расписанию) SensorGrid compaction (если `compaction.sensorgrid.enabled`) |
| `templates/hpa.yaml` | **HPA** (Horizontal Pod Autoscaler — автомасштаб по нагрузке) на `sensorgrid-generator` |
| `templates/ingress.yaml` | **Ingress** (входной HTTP(S)-трафик) по списку hosts (если `ingress.enabled`) |

**Чего нет:** `templates/minio.yaml`, clickhouse, redpanda, rbac, networkpolicy, monitoring. Эти объекты живут в [`../../manifests/`](../../manifests/).

---

## Когда использовать Helm vs manifests

| Задача | Что брать |
|--------|-----------|
| Поднять MinIO / CH / Redpanda в kind | [`../../manifests/`](../../manifests/) |
| Изучить values, labels, условные шаблоны | этот chart |
| Единый upgrade namespaces + опц. CronJob/HPA/Ingress | `helm upgrade --install …` |
| Прод / полный пакет платформы | chart ещё скелет — дописывать templates из manifests |

---

## Как установить

Нужны: kind-кластер ([`../../kind/README.md`](../../kind/README.md)), `helm`, `kubectl`.

```bash
# из корня репозитория
helm upgrade --install polylake k8s/helm/polylake \
  -n polylake --create-namespace

# посмотреть, что отрендерится без apply
helm template polylake k8s/helm/polylake

# статус release
helm status polylake -n polylake
kubectl get ns | findstr polylake
```

По умолчанию из `values.yaml`:

- создаются namespaces;
- **compaction** SensorGrid **включён** (`enabled: true`) — CronJob с образом `polylake/spark-jobs:0.1.0` (stub; без Secret/ConfigMap из manifests Job упадёт);
- **ingress** и **hpa** — `enabled: false`.

Примеры переопределений:

```bash
# без compaction cron
helm upgrade --install polylake k8s/helm/polylake -n polylake \
  --set compaction.sensorgrid.enabled=false

# включить Ingress (нужен nginx Ingress Controller в кластере)
helm upgrade --install polylake k8s/helm/polylake -n polylake \
  --set ingress.enabled=true
```

Платформу после/вместо этого всё равно ставьте манифестами:

```bash
kubectl apply -f k8s/manifests/minio.yaml
kubectl apply -f k8s/manifests/redpanda.yaml
kubectl apply -f k8s/manifests/clickhouse.yaml
```

---

## Values — что означают блоки

| Блок | Смысл сейчас |
|------|----------------|
| `namespace` / `generatorNamespace` | Куда класть платформу и генераторы |
| `minio` / `clickhouse` / `redpanda` | Образы, PVC size, NodePorts, credentials — **заготовка** под будущие templates (сейчас шаблоны их не читают, кроме имени Secret для CronJob) |
| `domains.*` | Флаги TransitPulse / MarketPulse / SensorGrid (HPA завязан на sensorgrid) |
| `compaction.sensorgrid` | Расписание, `Forbid`, образ job |
| `ingress` | className `nginx`, hosts → service/port |
| `hpa.sensorgrid` | min/max replicas, target CPU % |
| `iceberg` | `catalogUri`, `warehouse` — документирующие значения; ConfigMap в chart не создаётся (есть в `manifests/configmap-clickhouse.yaml`) |

Теория Helm: [`docs/kubernetes/helm-basics.md`](../../../docs/kubernetes/helm-basics.md).

---

## Удаление release

```bash
helm uninstall polylake -n polylake
# Namespace’ы Helm часто оставляет — удалите вручную при необходимости
kubectl delete ns polylake polylake-gen
```

---

## Связь с PolyLake

Chart задуман как единая точка install/upgrade lakehouse в ns `polylake`. На практике v1: **kind → manifests (платформа) → по желанию Helm** для namespaces/jobs/ingress. Когда templates для MinIO/CH/Redpanda появятся, `values.yaml` уже намекает на laptop-профиль (размеры PVC, NodePorts как в kind).
