# Skaffold — быстрый цикл разработки PolyLake

**Skaffold** — CLI от Google для итеративной разработки на **Kubernetes** (K8s — оркестратор контейнеров): сборка образов, загрузка в кластер, деплой **manifest** (манифест — YAML-описание ресурса)/Helm и **watch** (слежение за файлами — автопередеплой) с автоматическим передеплоем.

На ноутбуке PolyLake чаще через Compose; Skaffold удобен, когда правите consumer **SensorGrid** или Spark job и хотите «save → pod updated» без ручного `docker build` + `kind load`.

---

## Когда использовать

| Сценарий | Compose | Skaffold + kind |
|----------|---------|-----------------|
| Первый запуск платформы | ✓ primary | опционально |
| Правка Python ingest **TransitPulse** | возможно | ✓ |
| Дебаг **probe** (проверка живости/готовности пода)/readiness | проще в compose | ✓ ближе к прод K8s |
| CI | — | дублирует часть GitHub Actions |

---

## Минимальный `skaffold.yaml` (скелет)

Создайте в корне репозитория при необходимости:

```yaml
apiVersion: skaffold/v4beta11
kind: Config
metadata:
  name: polylake
build:
  local:
    push: false
  artifacts:
    - image: polylake/spark-jobs
      context: .
      docker:
        dockerfile: lakehouse/spark/Dockerfile
deploy:
  helm:
    releases:
      - name: polylake
        chartPath: k8s/helm/polylake
        namespace: polylake
        createNamespace: true
portForward:
  - resourceType: service
    resourceName: clickhouse
    namespace: polylake
    port: 8123
    localPort: 8123
```

`push: false` + kind → Skaffold загрузит образ в ноды через `kind load`.

---

## Профили доменов

```yaml
profiles:
  - name: generators
    deploy:
      kubectl:
        manifests:
          - k8s/manifests/hpa.yaml
```

Профиль `generators` подключает HPA для **MarketPulse** / **SensorGrid** в `polylake-gen`.

---

## Рабочий цикл

```bash
kind create cluster --config k8s/kind/cluster.yaml
skaffold dev
# правка compact_sensorgrid.py → пересборка → новый Job pod
```

`skaffold run` — одноразовый деплой без watch (ближе к CI).

---

## Сочетание с сырыми манифестами

Можно `deploy.kubectl.manifests` вместо Helm:

```yaml
deploy:
  kubectl:
    manifests:
      - k8s/manifests/namespace.yaml
      - k8s/manifests/configmap-clickhouse.yaml
      - k8s/manifests/statefulset-clickhouse.yaml
```

Helm chart `polylake` пока каркасный — Skaffold + flat YAML проще для обучения.

---

## Отличие от GitHub Actions

| | Skaffold | GitHub Actions |
|---|----------|----------------|
| Где | ноутбук | облако |
| Цель | скорость итерации | гейт качества |
| Секреты | локальный `.env` / `sops` | GitHub Secrets |

См. [ci-github-actions.md](./ci-github-actions.md).

---

## Troubleshooting

- `ImagePullBackOff` — не выполнена загрузка образа в kind; `skaffold dev` должен делать это сам при `push: false`.
- Порт занят — измените `localPort` в `portForward`.
- Долгий CH старт — увеличьте `startupProbe` ([probes.md](./probes.md)).