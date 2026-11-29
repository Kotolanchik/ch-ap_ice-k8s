# Concurrency (конкурентный доступ) и isolation (изоляция читателей) в Iceberg

**Concurrency** (конкурентный доступ) в **Apache Iceberg** строится на **snapshot isolation** (изоляция снимка — читатель видит фиксированную версию таблицы) и **optimistic concurrency** (оптимистичные commit без блокировок строк). Полный протокол: [acid-transactions.md](./acid-transactions.md).

## Snapshot isolation

Каждый commit создаёт новый **snapshot** (снимок таблицы). План запроса «запинен» на один snapshot; параллельные writes не ломают уже начатый `SELECT`.

Долгий отчёт Trino по `marketpulse.orders` и ночной Spark MERGE по возвратам — согласованные миры без dirty read.

## Optimistic retries

Писатель сравнивает базовую версию **table metadata** в catalog. Конфликт → перепланирование и retry. Симптом в логах Spark: `CommitFailedException`.

Снизить конфликты:

- scoped `overwrite` / `dynamic partition overwrite`;
- разные таблицы или **branches** ([branching-tagging.md](./branching-tagging.md));
- compaction только на **закрытых** партициях SensorGrid.

## Продуктовые сценарии

| Домен | Конфликт | Как жить |
|-------|----------|----------|
| **TransitPulse** | Два job правят `trips` за день | MERGE по ключу; избегать full overwrite |
| **MarketPulse** | Price feed + catalog job | Разные таблицы; MoR + периодический rewrite |
| **SensorGrid** | **Ingest** (приём) + compaction | Rewrite `days(event_ts) < today - 1` |

## Вопросы для собеса

1. Что такое **metadata.json** и tip of table? → [architecture.md](./architecture.md)
2. Чем Iceberg isolation отличается от Hive overwrite directory?
3. Serializable vs snapshot isolation — когда достаточно snapshot?

**SQL:** `lakehouse/sql/iceberg/12_acid_concurrency_notes.sql`  
**См. также:** [time-travel.md](./time-travel.md), [row-level-updates.md](./row-level-updates.md).
