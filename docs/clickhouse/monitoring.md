# Мониторинг ClickHouse — для собесов и ops

## Концепция

Мониторинг CH = **метрики процесса** + **system tables** (служебные таблицы `system.*`) + **логи** + **бизнес-SLA** (лаг Kafka, свежесть витрин). **Prometheus** (сбор метрик) + **Grafana** (дашборды) — де-факто стандарт; Altinity/ClickHouse exporter или встроенный endpoint.

Runnable диагностика: [`clickhouse/sql/13_system_tables_playbook.sql`](../../clickhouse/sql/13_system_tables_playbook.sql)

---

## Золотые сигналы (interview pack)

| Сигнал | Как смотреть | Плохо, когда |
|--------|--------------|--------------|
| Query latency | `query_log`, Grafana histogram | p95 растёт без роста данных |
| Error rate | `query_log` exceptions, `events` | всплеск FailedQuery |
| Parts count | `system.parts` | thousands per table |
| Merge backlog | `system.merges`, metrics Merge | merges не догоняют inserts |
| Disk | async metrics Disk* | <15–20% free |
| Replica delay | `system.replicas.absolute_delay` | растёт минутами/часами |
| Memory | OS metrics + query memory | OOM / aborted |
| Kafka lag | consumer group lag | витрины «вчерашние» |

---

## Метрики процесса

Endpoints (зависит от сборки):

- Prometheus: `GET http://clickhouse:9363/metrics`
- Или exporters рядом в Compose/K8s

Важные имена (могут отличаться префиксами):

- `ClickHouseMetrics_Query`
- `ClickHouseMetrics_Merge`
- `ClickHouseAsyncMetrics_ReplicasMaxAbsoluteDelay`
- `ClickHouseProfileEvents_InsertedRows`
- `ClickHouseProfileEvents_FailedQuery`

В SQL:

```sql
SELECT metric, value
FROM system.asynchronous_metrics
WHERE metric LIKE '%Disk%'
   OR metric LIKE '%Replica%'
   OR metric LIKE '%Memory%'
ORDER BY metric;
```

---

## Дашборд-панели PolyLake (что нарисовать)

1. **Inserts/s** по доменам (tp / mp / sg)  
2. **Parts per table** top-N  
3. **Replication delay** max  
4. **Query p95** readonly users  
5. **Kafka lag** `transitpulse.trip_events`  
6. **TTL / disk by volume** — **hot path** (горячий путь — Kafka/MergeTree realtime) vs **cold path** (холодный путь — озеро Iceberg)  
7. **Dictionary** (словарь) reload failures  
8. **Backup success** (`system.backups`)

---

## Алерты (практичный минимум)

| Алерт | Условие (идея) |
|-------|----------------|
| DiskLow | free < 20% |
| TooManyParts | parts > 300 на таблицу (подстроить) |
| ReplicaLag | absolute_delay > 300s |
| KafkaLagHigh | lag > N messages / age > 5m |
| MergeStuck | merges одинаковые > 1h |
| BackupFailed | status failed |
| ReadonlySpike | FailedQuery / timeout surge |

---

## Связь с system tables

Мониторинг не заменяет ad-hoc SQL:

- Алерт TooManyParts → playbook `system.parts`  
- Latency spike → `query_log` top  
- Dictionary NULL categories → `system.dictionaries`  

См. [system-tables.md](./system-tables.md).

---

## Логи

- `system.text_log` / файлы `clickhouse-server.log`
- `system.query_log` — must-have для postmortem
- `system.part_log` — расследование merges/мутаций
- Keeper logs — отдельно при replication issues

В K8s: Loki/ELK + labels `app=clickhouse`, `domain=…`.

---

## SLA по доменам

| Домен | SLA свежести | Метрика |
|-------|--------------|---------|
| TransitPulse live map | < 30–60s | Kafka lag + max(ts) в raw |
| MarketPulse seller daily | < 1h | max(day) витрины vs wall clock |
| SensorGrid alerts | < 2–5 min | lag pipeline + alert table |

Бизнес-метрика часто важнее «CPU 70%».

```sql
-- Свежесть TransitPulse
SELECT max(ts) AS max_ts, now() - max(ts) AS delay
FROM demo.tp_trips_raw;
```

---

## Нагрузка фоновых задач

Следить не только за SELECT:

- merges / mutations concurrency
- fetches реплик
- moves TTL TO VOLUME
- dictionary reloads
- backups

Перегруженный background pool → inserts ждут, parts копятся — замкнутый круг.

---

## Tracing и query_id

Каждый запрос имеет `query_id`. Прокидывайте из приложения / Grafana:

```sql
SELECT * FROM system.query_log WHERE query_id = '...';
```

OpenTelemetry support в новых CH — плюс на senior-собесе.

---

## Вопросы на собеседовании

- Какие 5 метрик ClickHouse выли на дашборд первыми?
- Как детектить too many parts?
- Чем replica lag отличается от Kafka lag?
- Как измерить свежесть витрины TransitPulse?
- Какие алерты критичны overnight?
- Где смотреть failed backups?
- Почему merges важны для insert latency?
- Как связать Grafana алерт с system.query_log?
- Что мониторить у словарей MarketPulse?
- Репликация здорова, а данные «старые» — что ещё проверить?

## Связанные документы

- [system-tables.md](./system-tables.md)
- [keeper-and-replication.md](./keeper-and-replication.md)
- [kafka-engine.md](./kafka-engine.md)
- [backups.md](./backups.md)
- [ttl-complete.md](./ttl-complete.md)
