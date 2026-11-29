# Observability (наблюдаемость): probes, metrics, логи

## Probes (probe — проверка живости/готовности пода)

| Probe | Вопрос | Действие при fail |
|-------|--------|-------------------|
| **liveness** (проба живости) | Процесс жив? | Restart контейнера |
| **readiness** (проба готовности) | Готов принимать трафик? | Убрать из **Service** (сервис — стабильный DNS) endpoints |
| **startup** (проба старта) | Долгий старт (CH)? | Отложить liveness до готовности |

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

Стек: **Prometheus** (система мониторинга с pull-моделью) + **ServiceMonitor** (CRD для декларативного scrape) или annotations.

Типичные метрики PolyLake:

| Источник | Что смотреть |
|----------|--------------|
| ClickHouse | query time, merges, memory |
| MinIO | S3 request rate/errors |
| Redpanda | consumer lag |
| Spark jobs | duration, failed commits |
| App generators | events/sec по доменам |

На **kind** (Kubernetes in Docker — локальный K8s в Docker) достаточно `kubectl top` + логи; ниже — полный контур для собеса и заглушки в `k8s/manifests/monitoring/`.

---

## Prometheus

**Prometheus** — система мониторинга с pull-моделью: периодически забирает метрики по HTTP с targets и хранит их как временные ряды.

Ключевые объекты:

| Объект | Назначение |
|--------|------------|
| `scrape_config` | Кто и по какому пути опрашивается |
| **ServiceMonitor** | CRD Prometheus Operator — декларативный scrape по Service labels |
| `recording rule` / `alert` | Агрегация и алерты |

Скелет без Operator: `k8s/manifests/monitoring/monitoring.yaml` — ConfigMap с targets:

- `clickhouse:9363` — встроенный Prometheus endpoint (если включён в CH)
- `minio:9000` — `/minio/v2/metrics/cluster`
- `redpanda:9644` — admin/metrics API

Product metrics:

| Домен | Метрика | Зачем |
|-------|---------|-------|
| SensorGrid | consumer lag (Redpanda) | дыры в telemetry |
| MarketPulse | ingest rate / errors | flash-sale |
| TransitPulse | query latency CH | SLA витрин trips |

---

## Grafana

**Grafana** — UI для дашбордов и алертинга поверх Prometheus/Loki/ClickHouse.

Заглушка: `k8s/manifests/monitoring/grafana.yaml` — datasource Prometheus + Loki.

Рекомендуемые панели PolyLake:

1. **SensorGrid** — lag + CronJob `compact-sensorgrid` success/fail
2. **ClickHouse** — disk usage PVC, merge duration, memory
3. **MinIO** — 5xx rate (writers **MarketPulse** / Iceberg commits)

NodePort `30300` на kind; пароль в манифесте — только demo ([secrets-management.md](./secrets-management.md)).

---

## Loki

**Loki** — система агрегации логов, индексирует метки (labels), а не полнотекст по умолчанию — дешевле ELK для Kubernetes.

Заглушка: `k8s/manifests/monitoring/loki.yaml`.

Labels для consumers:

```json
{"domain":"sensorgrid","topic":"sensorgrid.telemetry.raw","partition":"3"}
```

Запрос в Grafana: `{namespace="polylake", domain="transitpulse"} |= "ingest error"`.

Позже — **Promtail** / Grafana Agent DaemonSet на нодах; в скелете достаточно `kubectl logs` + Loki **stub** (заглушка — учебный каркас без полного стека) для рассказа на интервью.

---

## Связка метрик и HPA

Custom metrics (lag) → **Prometheus Adapter** (мост метрик в API autoscaler) → **HPA** (Horizontal Pod Autoscaler — автомасштабирование подов по нагрузке) v2 `type: Pods` / `type: External`.

См. `k8s/manifests/hpa.yaml` (CPU demo) и [hpa-resources.md](./hpa-resources.md).

Детали проб: [probes.md](./probes.md).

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
