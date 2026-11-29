# kind cluster для PolyLake

Локальный Kubernetes для платформы lakehouse (MinIO, ClickHouse, Redpanda, jobs).

## Требования

- Docker Desktop / Docker Engine
- [kind](https://kind.sigs.k8s.io/)
- `kubectl`
- (опционально) `helm`

## Создание

```bash
kind create cluster --config k8s/kind/cluster.yaml
kubectl cluster-info --context kind-polylake
```

## Манифесты

```bash
kubectl apply -f k8s/manifests/namespace.yaml
kubectl apply -f k8s/manifests/minio.yaml
kubectl apply -f k8s/manifests/redpanda.yaml
kubectl apply -f k8s/manifests/clickhouse.yaml
```

Или Helm:

```bash
helm upgrade --install polylake k8s/helm/polylake -n polylake --create-namespace
```

## Порты с хоста (см. cluster.yaml)

| Сервис | Host | NodePort |
|--------|------|----------|
| MinIO API | 9000 | 30090 |
| MinIO Console | 9001 | 30091 |
| ClickHouse HTTP | 8123 | 30123 |
| ClickHouse native | 9009 | 30900 |
| Redpanda Kafka | 9092 | 30902 |

## Удаление

```bash
kind delete cluster --name polylake
```

Документация: `docs/kubernetes/kind-local.md`.
