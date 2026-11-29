# Helm basics — chart `polylake`

Структура:

```
k8s/helm/polylake/
  Chart.yaml
  values.yaml
  templates/
    _helpers.tpl
    namespace.yaml
```

```bash
helm upgrade --install polylake k8s/helm/polylake -n polylake --create-namespace
helm template polylake k8s/helm/polylake -f k8s/helm/polylake/values.yaml
```

values включают флаги `minio.enabled`, `clickhouse.enabled`, `redpanda.enabled`.

## Вопросы

1. Чем chart version отличается от appVersion?
2. Зачем `_helpers.tpl`?
3. hooks pre-install — пример для bucket init?
