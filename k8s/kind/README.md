# kind — локальный Kubernetes для PolyLake

```bash
kind create cluster --config k8s/kind/cluster.yaml
kubectl apply -f k8s/manifests/namespace.yaml
# далее: helm upgrade --install polylake k8s/helm/polylake -n polylake
```

Фаза 2: перенос сервисов из Compose в манифесты/Helm. Compose остаётся primary для local-first v1.
