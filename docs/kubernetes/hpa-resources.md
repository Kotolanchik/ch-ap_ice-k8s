# HPA (Horizontal Pod Autoscaler — автомасштабирование подов по нагрузке) и Resource requests/limits

## requests (запрос ресурсов — гарантия планировщику) vs limits (лимит — верхняя крышка)

| | requests | limits |
|--|----------|--------|
| Смысл | Гарантия планировщику | Верхняя крышка |
| CPU | Влияет на scheduling | throttle при превышении |
| Memory | Scheduling | **OOMKill** (убийство контейнера по нехватке памяти) при превышении |

Правило PolyLake:

- Ставьте **requests** всегда (иначе Bin packing хаос).
- Memory limit ≈ реалистичный пик; не «1Gi request / 16Gi limit» без нужды (overcommit риск).

Пример consumer SensorGrid:

```yaml
resources:
  requests:
    cpu: "200m"
    memory: "512Mi"
  limits:
    cpu: "1"
    memory: "1Gi"
```

ClickHouse: выше memory request; limit с запасом под merge/query.

---

## Horizontal Pod Autoscaler

HPA масштабирует **replicas** (число реплик) **Deployment** (контроллер для stateless-реплик)/**StatefulSet** (контроллер для stateful-приложений с стабильной идентичностью) по метрикам.

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: sensorgrid-generator
  namespace: polylake-gen
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: sensorgrid-generator
  minReplicas: 1
  maxReplicas: 10
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 70
```

### Что масштабировать HPA

| Цель | Да/Нет | Почему |
|------|--------|--------|
| Generators (нагрузочные) | Да | Имитация IoT storm / flash sale |
| Kafka consumers | Да осторожно | Упирается в # partitions |
| Iceberg REST catalog | Слабо | Обычно хватает 1–2 |
| ClickHouse | Обычно нет HPA | Stateful, шардирование иное |
| Compaction **CronJob** (задание по расписанию) | Нет | Это **Job** (одноразовый batch), не Deployment |

**MarketPulse flash-sale:** HPA на `clicks-consumer` + увеличение partitions топика заранее.  
**SensorGrid:** HPA генераторов для демо; consumers масштабировать по lag (custom metrics).

---

## Custom metrics (рассказ)

Прод: KEDA/Prometheus adapter → scale by Kafka lag (`messages_behind`).  
На собесе: «CPU HPA — baseline; для consumers правильнее lag-based».

---

## QoS classes (классы качества обслуживания pod)

- **Guaranteed:** request=limit по всем контейнерам
- **Burstable:** request < limit
- **BestEffort:** без requests/limits (избегайте в PolyLake)

CH и MinIO → ближе к Guaranteed/Burstable с адекватными requests.

---

## Interview Q&A

**Q: Почему pod OOMKilled при наличии free node memory?**  
A: Превышен **limit** контейнера, не capacity ноды.

**Q: HPA не масштабирует — с чего начать?**  
A: **metrics-server** (агент метрик CPU/памяти для HPA) установлен? requests заданы? utilization недостижим из-за низкого request?

**Q: Можно ли HPA на 0?**  
A: Обычный HPA min≥1; scale-to-zero — KEDA/serverless паттерны.
