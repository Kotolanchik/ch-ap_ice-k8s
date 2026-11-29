# Operators pattern

## Идея

Operator = controller + CRD. Вместо ручных STS для ClickHouse — ClickHouse Operator; для Kafka — Strimzi; для Spark — Spark Operator.

PolyLake v1 сознательно использует **plain manifests**, чтобы на интервью объяснить слой ниже operator.

## Когда operator окупается

- Много кластеров/шардов CH
- Сложный rolling upgrade
- Backup CR, metrics sidecars из коробки

## Вопросы

1. Что такое reconcile loop?
2. Чем CRD отличается от ConfigMap?
3. Риски operator lock-in?
