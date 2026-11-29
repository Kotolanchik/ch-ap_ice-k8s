# Observability: probes, metrics, логи

## Probes

| Probe | Вопрос | Действие при fail |
|-------|--------|-------------------|
| **liveness** | Процесс жив? | Restart контейнера |
| **readiness** | Готов принимать трафик? | Убрать из Service endpoints |
| **startup** | Долгий старт (CH)? | Отложить liveness до готовности |

### ClickHouse

```yaml
startupProbe:
  httpGet: { path: /ping, port: 8123 }
  failureThreshold: 30
  periodSeconds: 10
readinessProbe:
  httpGet: { path: /ping, port: 8123 }
  periodSeconds: 5
livenessProbe:
  httpGet: { path: /ping, port: 8123 }
  periodSeconds: 15
```

Не делайте liveness слишком агрессивным на CH — ложные рестарты рвут merges.

### MinIO / Redpanda

- MinIO: HTTP health на API port.
- Redpanda: native admin / readiness endpoint из чарта.

### Consumers

`/ready` = «подключены к Kafka + catalog reachable»; иначе не принимайте traffic (если есть Service).

---

## Metrics scraping

Стек: **Prometheus** + ServiceMonitor (Prometheus Operator) или annotations.

Типичные метрики PolyLake:

| Источник | Что смотреть |
|----------|--------------|
| ClickHouse | query time, merges, memory |
| MinIO | S3 request rate/errors |
| Redpanda | consumer lag |
| Spark jobs | duration, failed commits |
| App generators | events/sec по доменам |

На kind достаточно `kubectl top` + логи; в рассказе для собеса опишите полный контур Prometheus/Grafana/Loki.

---

## Логи

- `kubectl logs deploy/clickhouse -n polylake`
- Sidecar/agent → Loki/ELK для корреляции ingest ошибок MarketPulse refunds.

Структурированные JSON-логи consumers с полями `domain`, `topic`, `partition`.

---

## Алерты (продуктовые)

1. SensorGrid consumer lag > N минут → риск дыр в telemetry.
2. Compaction CronJob failed > 2 раза → tiny files explosion.
3. ClickHouse disk PVC > 85%.
4. MinIO 5xx → остановка writers.

---

## Interview Q&A

**Q: readiness fail убивает pod?**  
A: Нет, только исключает из Service. Liveness — рестарт.

**Q: Зачем startupProbe?**  
A: Чтобы liveness не убивал медленно стартующий CH/JVM.

**Q: Чем metrics лучше логов для lag?**  
A: Числовые временные ряды, HPA/алерты; логи — для причин.
