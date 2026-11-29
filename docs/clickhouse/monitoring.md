# Мониторинг ClickHouse для интервью и ops

## Что смотреть ежедневно

1. **Parts explosion** — `system.parts` слишком много active parts → lag merges.
2. **Replication queue** — `system.replication_queue` (если Replicated*).
3. **Slow queries** — `system.query_log` / `query_thread_log`.
4. **Disk** — `system.disks`, policy hot/cold.
5. **Kafka lag** — внешний consumer group + `system.kafka_consumers` (версии CH).

## Ключевые метрики

- `Merge`, `ReplicatedPartFailedFetches`
- Latency INSERT/SELECT p95 из query_log
- `ZooKeeper`/`Keeper` session expirations

## Playbook

См. SQL: [`clickhouse/sql/13_system_tables_playbook.sql`](../../clickhouse/sql/13_system_tables_playbook.sql)

## Вопросы

1. Как понять, что TTL не применяется?
2. Симптомы too many parts?
3. Чем `system.merges` отличается от `system.part_log`?
