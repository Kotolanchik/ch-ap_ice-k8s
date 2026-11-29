# Pods и Deployments в PolyLake

## Pod (под — минимальная единица запуска в K8s)

Минимальная единица: один или несколько контейнеров с общей сетью и томами. **Не** создавайте «голые» Pod в проде для долгоживущих сервисов — используйте контроллеры.

## Deployment (контроллер для stateless-реплик)

Декларативное число реплик, **rolling update** (постепенное обновление — без простоя всех реплик), rollback. Подходит для **stateless** или «state во внешнем **PVC** (PersistentVolumeClaim — запрос постоянного тома)/сервисе».

### Что деплоим Deployment'ами

| Компонент | Почему Deployment |
|-----------|-------------------|
| Iceberg REST **catalog** (каталог метаданных таблиц) | Stateless, state в MinIO + backend DB |
| Kafka/Redpanda **consumers** (ingest) | Горизонтальное масштабирование |
| Генераторы событий | Легко масштабировать **HPA** (Horizontal Pod Autoscaler — автомасштабирование подов по нагрузке) |
| Trino coordinator/worker* | Часто StatefulSet/спец-чарты, но концепт «реплики» тот же |
| Мини-API query gateway | Stateless |

\*В проде Trino/Spark часто свои чарты; на собесе важно обосновать выбор.

### Что обычно НЕ Deployment

| Компонент | Лучше |
|-----------|-------|
| ClickHouse | **StatefulSet** (контроллер для stateful-приложений с стабильной идентичностью) / Operator |
| MinIO single-node demo | StatefulSet + PVC (или Deployment+PVC аккуратно) |
| Keeper / ZooKeeper | StatefulSet |
| Redpanda brokers | StatefulSet / Operator |

---

## Пример: consumer MarketPulse

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: marketpulse-clicks-consumer
  namespace: polylake
spec:
  replicas: 2
  selector:
    matchLabels:
      app: mp-clicks-consumer
  template:
    metadata:
      labels:
        app: mp-clicks-consumer
        domain: marketpulse
    spec:
      serviceAccountName: polylake-consumer
      containers:
        - name: consumer
          image: polylake/clicks-consumer:0.1.0
          resources:
            requests: { cpu: "100m", memory: "256Mi" }
            limits: { cpu: "500m", memory: "512Mi" }
          envFrom:
            - secretRef: { name: minio-credentials }
            - configMapRef: { name: kafka-endpoints }
          readinessProbe:
            httpGet: { path: /ready, port: 8080 }
            periodSeconds: 5
```

Аналогично: `transitpulse-trips-consumer`, `sensorgrid-telemetry-consumer`.

---

## Rolling update (постепенное обновление реплик)

```yaml
strategy:
  type: RollingUpdate
  rollingUpdate:
    maxUnavailable: 0
    maxSurge: 1
```

Для consumers: следите за Kafka consumer group — rolling не должен терять партиции надолго (`maxUnavailable: 0` предпочтительнее на малых репликах).

---

## Labels и селекторы

Стабильный набор:

```
app: ...
domain: transitpulse|marketpulse|sensorgrid
tier: ingest|query|storage|ops
```

Нужны для **Service** (сервис — стабильный DNS и балансировка), HPA, **NetworkPolicy** (сетевые правила на уровне pod), метрик.

---

## Interview Q&A

**Q: Deployment vs StatefulSet?**  
A: Deployment — взаимозаменяемые реплики; StatefulSet — стабильные имена, ordered scale, по PVC на pod.

**Q: Зачем replicas=2 на consumer?**  
A: HA и параллелизм по партициям Kafka; для SensorGrid storm — плюс HPA.

**Q: Что будет при kill pod?**  
A: **ReplicaSet** (контроллер числа реплик Deployment) создаст новый; in-flight без checkpoint могут дублировать → consumers должны быть idempotent (Iceberg overwritePartitions / dedup keys).
