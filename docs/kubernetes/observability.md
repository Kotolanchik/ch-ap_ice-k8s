# Observability: probes и метрики

## Probes

ClickHouse readiness: HTTP `/ping` (уже в манифесте).

| Probe | Смысл |
|-------|-------|
| liveness | процесс жив; осторожно для CH (долгие запросы ≠ dead) |
| readiness | готов принимать трафик |
| startup | медленный старт STS |

## Metrics

- CH `system.metrics` + exporter
- Kafka consumer lag
- MinIO disk

## Вопросы

1. Почему агрессивный liveness вреден для CH?
2. Как связать kubectl top и OOM?
3. Что показать в demo на собеседовании?
