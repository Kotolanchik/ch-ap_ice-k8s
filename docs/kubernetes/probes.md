# Probes — liveness, readiness, startup

**Probe** (probe — проверка живости/готовности пода) — периодическая проверка здоровья контейнера, которую kubelet выполняет по HTTP/TCP/exec. Результат влияет на рестарты и попадание pod'а в **Service** endpoints.

В PolyLake пробы отделяют «процесс жив» от «готов принимать ingest/query» — критично для **ClickHouse** (долгий старт merges) и Kafka consumers **TransitPulse** / **SensorGrid**.

---

## Три типа

| Probe | Вопрос | Действие при fail |
|-------|--------|-------------------|
| **startupProbe** (проба старта) | Завершился ли долгий старт? | Блокирует liveness до успеха |
| **readinessProbe** (проба готовности) | Можно слать трафик / считать в Service? | Pod исключается из endpoints |
| **livenessProbe** (проба живости) | Процесс не завис? | **Restart** контейнера |

**readiness** не убивает pod — только снимает с балансировки. Типичная ошибка на собесе: путать с liveness.

---

## ClickHouse (HTTP `/ping`)

Скелет из `k8s/manifests/clickhouse.yaml`:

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
  periodSeconds: 20
```

Правила:

- Агрессивный liveness на CH → ложные рестарты во время merge → «рвёт» **MarketPulse** batch-запросы.
- startupProbe даёт до ~5 минут на cold start без kill.

---

## MinIO и Redpanda

| Сервис | Проверка | Домен |
|--------|----------|-------|
| MinIO | HTTP `/minio/health/live` | Iceberg warehouse всех доменов |
| Redpanda | admin readiness (порт admin API) | lag **SensorGrid**, trips **TransitPulse** |

Если catalog недоступен, consumer **не** должен быть Ready — иначе ingest в «чёрную дыру».

---

## Consumers и генераторы

Паттерн readiness для **Deployment** (контроллер для stateless-реплик) в `polylake-gen`:

```yaml
readinessProbe:
  httpGet:
    path: /ready
    port: 8080
  periodSeconds: 5
```

`/ready` = подключение к `redpanda:9092` + доступность REST catalog. Для **MarketPulse** flash-sale генераторов liveness мягче: рестарт срывает синтетический пик.

---

## TCP и exec

- **TCP socket** — когда нет HTTP (native CH `9000` иногда для внутренних проверок).
- **exec** — `clickhouse-client --query 'SELECT 1'` (тяжелее, реже в demo).

---

## Связь с Ingress и HPA

- Not Ready → **Ingress** (входной HTTP(S)-трафик снаружи кластера) controller не шлёт трафик на pod.
- **HPA** (Horizontal Pod Autoscaler — автомасштабирование подов по нагрузке) смотрит на **resources** или custom metrics; readiness косвенно влияет на задержки при scale-out.

Подробнее метрики: [observability.md](./observability.md).

---

## Interview Q&A

**Q: Зачем startupProbe, если есть readiness?**  
A: Без startup liveness может убить контейнер до окончания инициализации JVM/CH.

**Q: Probe failed в Events — что смотреть?**  
A: `kubectl describe pod`, логи, сетевую политику ([networking.md](./networking.md)), таймауты.

Дублирующий раздел в [observability.md](./observability.md) оставлен кратким — этот файл — primary для темы Probes.