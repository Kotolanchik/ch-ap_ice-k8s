# CI: GitHub Actions для PolyLake на Kubernetes

**GitHub Actions** — встроенная в GitHub **CI/CD**-система (непрерывная интеграция и доставка): workflow по событиям репозитория (push, PR) запускает jobs на runner'ах.

Цель для PolyLake: на каждый PR проверить манифесты, образы Spark jobs и (опционально) поднять **kind** (Kubernetes in Docker — локальный K8s в Docker)-кластер со **smoke** (дымовая проверка — быстрый smoke-тест) ingest **TransitPulse**.

---

## Контур пайплайна

```
push/PR → lint YAML → build spark-jobs image → kind e2e (optional) → helm template dry-run
```

| Stage | Что проверяем | Домен |
|-------|---------------|-------|
| `kubectl apply --dry-run=client` (**dry-run** — проверка без записи в API) | синтаксис `k8s/manifests/` | платформа |
| `helm template` | рендер `k8s/helm/polylake` | все домены |
| `kubeconform` / `kube-linter` | схема API | — |
| kind job | apply ns + minio + redpanda | **smoke** (дымовая проверка — быстрый smoke-тест) |
| push image | `polylake/spark-jobs` | SensorGrid compact |

---

## Пример workflow (скелет)

Файл: `.github/workflows/k8s-ci.yml` (создайте при подключении CI):

```yaml
name: k8s-manifests
on:
  pull_request:
    paths:
      - 'k8s/**'
      - 'docs/kubernetes/**'
jobs:
  validate:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install tools
        run: |
          curl -sSL https://github.com/yannh/kubeconform/releases/download/v0.6.4/kubeconform-linux-amd64.tar.gz | tar xz
          sudo mv kubeconform /usr/local/bin/
      - name: Validate manifests
        run: |
          kubeconform -summary k8s/manifests/*.yaml
          kubeconform -summary k8s/manifests/monitoring/*.yaml
      - name: Helm dry-run
        run: |
          helm template polylake k8s/helm/polylake -n polylake > /tmp/rendered.yaml
          kubeconform -summary /tmp/rendered.yaml
```

Секреты (`MINIO_*`, registry token) — в **GitHub Secrets**, не в YAML ([secrets-management.md](./secrets-management.md)).

---

## kind в CI (e2e skeleton)

```yaml
  e2e-kind:
    runs-on: ubuntu-latest
    needs: validate
    steps:
      - uses: actions/checkout@v4
      - uses: helm/kind-action@v1
        with:
          cluster_config: k8s/kind/cluster.yaml
      - name: Deploy platform
        run: |
          kubectl apply -f k8s/manifests/namespace.yaml
          kubectl apply -f k8s/manifests/minio.yaml
          kubectl apply -f k8s/manifests/redpanda.yaml
          kubectl wait --for=condition=ready pod -l app=minio -n polylake --timeout=180s
      - name: CronJob dry run
        run: kubectl apply --dry-run=server -f k8s/manifests/cronjob-compact.yaml
```

Полный ingest **MarketPulse** в CI дорог по времени — достаточно Ready pod'ов и `SELECT 1` в CH.

---

## Сборка образов

```yaml
      - uses: docker/build-push-action@v6
        with:
          context: .
          file: lakehouse/spark/Dockerfile
          push: ${{ github.ref == 'refs/heads/main' }}
          tags: ghcr.io/${{ github.repository }}/spark-jobs:${{ github.sha }}
```

В манифестах Job/CronJob позже переключите `image:` на digest из GHCR.

---

## Кэш и матрица доменов

Матрица `domain: [transitpulse, marketpulse, sensorgrid]` для запуска unit-тестов SQL/скриптов (`clickhouse/sql/`, `lakehouse/spark/jobs/`).

---

## Interview talking points

1. **Dry-run client vs server** — server ловит admission/CRD.
2. Почему compaction CronJob проверяем `concurrencyPolicy: Forbid` в CI ([jobs-cronjobs.md](./jobs-cronjobs.md)).
3. Подпись образов / SLSA — за пределами скелета, но упомянуть для прод **TransitPulse** PII.

См. [skaffold.md](./skaffold.md) для локального цикла разработчика.