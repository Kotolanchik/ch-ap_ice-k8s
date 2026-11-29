# System tables — playbook отладки

## Концепция

Служебные таблицы в БД **`system`** — главный инструмент SRE/разработчика ClickHouse: parts, merges, запросы, метрики, кластер, словари. На собеседовании ожидают **порядок расследования**, а не заучивание всех колонок.

Runnable playbook: [`clickhouse/sql/13_system_tables_playbook.sql`](../../clickhouse/sql/13_system_tables_playbook.sql)

---

## Карта ключевых таблиц

| Таблица | Зачем |
|--------|-------|
| `system.parts` | куски данных, размеры, TTL, диск, partition |
| `system.part_log` | история событий parts (создание, merge, mutate) |
| `system.merges` | текущие merges |
| `system.mutations` | ALTER UPDATE/DELETE прогресс |
| `system.query_log` | история запросов, ошибки, read_rows |
| `system.processes` | сейчас выполняющиеся запросы |
| `system.metrics` / `asynchronous_metrics` | gauges |
| `system.events` | counters с старта |
| `system.clusters` | топология |
| `system.replicas` | лаг репликации |
| `system.dictionaries` | словари |
| `system.kafka_consumers` | Kafka engine (если есть) |
| `system.ttl_log` | применение TTL |
| `system.text_log` / `error_log` | логи |

`query_log` пишется только если включён в конфиге (`query_log` section) — на демо-стенде обычно включён.

---

## Playbook 1: «Диск кончается / слишком много parts»

```sql
SELECT
    database, table,
    count() AS parts,
    sum(bytes_on_disk) AS bytes,
    sum(rows) AS rows
FROM system.parts
WHERE active
GROUP BY database, table
ORDER BY bytes DESC
LIMIT 20;

SELECT database, table, partition, name, rows, bytes_on_disk, disk_name
FROM system.parts
WHERE active AND database = 'demo'
ORDER BY bytes_on_disk DESC
LIMIT 50;
```

Симптомы: thousands of parts → insert маленькими пачками / partitions слишком гранулярные.  
Лечение: батчить INSERT, пересмотреть PARTITION BY, смотреть merges.

---

## Playbook 2: «Медленный SELECT»

1. `system.processes` — что бежит сейчас, `elapsed`, `read_rows`, `memory_usage`
2. `EXPLAIN indexes = 1` / `EXPLAIN PIPELINE`
3. `system.query_log` — `read_rows`, `result_rows`, `memory_usage`, exception
4. Проверить, попал ли фильтр в префикс ORDER BY / partition prune

```sql
SELECT
    query_id,
    user,
    query,
    read_rows,
    read_bytes,
    result_rows,
    memory_usage,
    query_duration_ms,
    exception
FROM system.query_log
WHERE type = 'QueryFinish'
  AND event_time > now() - INTERVAL 1 HOUR
ORDER BY query_duration_ms DESC
LIMIT 20;
```

---

## Playbook 3: «INSERT/MV не успевает / Kafka лаг»

- Рост `system.parts` у target
- Ошибки в `query_log` / text_log
- `system.merges` — долгие merges блокируют
- Kafka: `system.kafka_consumers`, внешний consumer lag

**TransitPulse:** лаг trip_events → сначала parts/merges на `tp_trips_raw`, потом consumer group.

---

## Playbook 4: «TTL не удаляет»

```sql
SELECT name, delete_ttl_info_min, delete_ttl_info_max, rows
FROM system.parts
WHERE active AND table = 'sg_telemetry';

SELECT * FROM system.ttl_log
ORDER BY event_time DESC
LIMIT 20;

ALTER TABLE demo.sg_telemetry MATERIALIZE TTL;
```

См. [ttl-complete.md](./ttl-complete.md).

---

## Playbook 5: «Репликация отстаёт»

```sql
SELECT * FROM system.replicas WHERE absolute_delay > 0 OR queue_size > 0;
SELECT * FROM system.zookeeper WHERE path = '/' LIMIT 10; -- connectivity smoke (дымовой тест связи с Keeper)
```

Keeper down → очередь растёт, inserts могут отказывать при `insert_quorum` и т.п.

---

## system.metrics / events (шпаргалка)

```sql
SELECT * FROM system.metrics
WHERE metric IN (
  'Query', 'Merge', 'PartMutation',
  'ReplicatedFetch', 'BackgroundPoolTask'
);

SELECT * FROM system.events
WHERE event IN (
  'InsertedRows', 'InsertedBytes',
  'MergedRows', 'RejectedInserts',
  'QueryTimeMicroseconds'
);
```

`asynchronous_metrics`: `OSMemoryAvailable`, `DiskAvailable_*`, `ReplicasMaxAbsoluteDelay`.

---

## system.processes — «убить запрос»

```sql
SELECT query_id, user, elapsed, read_rows, query
FROM system.processes;

KILL QUERY WHERE query_id = '...';
```

На кластере: `KILL QUERY ON CLUSTER ...`.

---

## Доменные сценарии

| Симптом | Домен | Куда смотреть |
|---------|-------|---------------|
| Дашборд ETA пустой | TransitPulse | kafka_consumers, parts raw, MV errors |
| Категории SKU NULL | MarketPulse | system.dictionaries |
| Диск IoT забит | SensorGrid | parts + ttl_log + disk_name |
| Расхождение шардов | любой | clusters + Distributed settings |

---

## Вопросы на собеседовании

- С чего начнёте отладку slow query?
- Чем `system.parts` отличается от `part_log`?
- Как найти top тяжёлых запросов за час?
- Как понять, что merges не успевают?
- Где увидеть replication delay?
- Как диагностировать «TTL не работает»?
- Что такое active part?
- Зачем `query_log` type QueryStart/QueryFinish/Exception?
- Как emergency-stopнуть runaway query?
- Какие 5 system-таблиц вы обязаны знать?

## Связанные артефакты

- SQL: [`13_system_tables_playbook.sql`](../../clickhouse/sql/13_system_tables_playbook.sql)
- [monitoring.md](./monitoring.md), [ttl-complete.md](./ttl-complete.md)
