# Networking и NetworkPolicy

## Цели

Ограничить: генераторы → только Redpanda; ClickHouse → MinIO; запретить произвольный egress.

```yaml
policyTypes: [Ingress, Egress]
ingress:
  - from:
      - podSelector:
          matchLabels:
            app: analytics
    ports:
      - port: 8123
```

## DNS

`clickhouse.polylake.svc.cluster.local`

## Вопросы

1. Default-deny — с чего начать?
2. Зачем CNI важен для NetworkPolicy?
3. Как отладить DNS внутри Pod?
