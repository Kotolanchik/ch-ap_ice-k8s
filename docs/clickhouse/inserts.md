# Вставка данных (INSERT): батчи, async_insert, форматы

## Концепция

Производительность ClickHouse на записи определяется **размером батча**, **числом parts**, **форматом** и **режимом async. Это критично для **SensorGrid** (много мелких сообщений) и ingestion **TransitPulse** из Kafka.

Runnable: [`22_async_inserts.sql`](../../clickhouse/sql/22_async_inserts.sql)

См. физику parts: [architecture.md](./architecture.md)

---

## Почему батчинг обязателен

Каждый крупный `INSERT` создаёт part(ы). Много мелких вставок →:

- рост `system.parts`
- очередь merges
- деградация SELECT и Keeper

Ориентиры (зависят от железа):

| Размер батча | Комментарий |
|--------------|-------------|
| 10k–100k строк | типичный HTTP/клиент |
| 1–16 MiB сжатых данных | альтернативная метрика |
| 1 INSERT/сек на таблицу | верхняя граница без async на **hot path** (горячем пути ingest) |

**MarketPulse** ETL: редкие крупные блоки ночью.  
**SensorGrid**: агрегировать на шлюзе 5–30 сек перед INSERT.

---

## INSERT синтаксис и источники

```sql
INSERT INTO polylake.sg_samples
SELECT … FROM …;

INSERT INTO polylake.sg_samples VALUES (…), (…), …;

INSERT INTO polylake.sg_samples
FROM INFILE '/var/lib/clickhouse/user_files/batch.parquet'
FORMAT Parquet;
```

`INSERT … SELECT` из MV/Kafka — основной pipeline TransitPulse.

---

## Форматы (formats)

| Format | Когда |
|--------|--------|
| **Native** | самый эффективный между CH узлами |
| **JSONEachRow** | HTTP API, произвольные сервисы |
| **RowBinary** | компактный бинарный из своих агентов |
| **Parquet / ORC** | загрузка lake-файлов |
| **CSV / TSV** | ад-hoc, осторожно с типами |

Настройки парсинга:

- `input_format_skip_unknown_fields` — JSON с лишними ключами
- `date_time_input_format` — best_effort vs strict
- `max_partitions_per_insert_block` — защита от шторма партиций

**TransitPulse** Kafka MV: обычно `JSONEachRow` или `Avro` в engine-настройках.

---

## async_insert (асинхронная вставка)

**async_insert** (асинхронная вставка — сервер буферизует мелкие INSERT в один part) — сбрасывает block/part при порогах.

Ключевые settings:

| Setting | Смысл |
|---------|--------|
| `async_insert = 1` | включить на сессии/профиле |
| `wait_for_async_insert = 1` | клиент ждёт успешного flush (надёжнее) |
| `wait_for_async_insert = 0` | fire-and-forget; риск потери при crash |
| `async_insert_max_data_size` | порог байт |
| `async_insert_busy_timeout_ms` | порог по времени |

```sql
INSERT INTO polylake.sg_ping
SETTINGS async_insert = 1, wait_for_async_insert = 1
VALUES (1, now());
```

**SensorGrid HTTP collectors:** профиль с async + wait=1.  
**Latency-sensitive TransitPulse:** kafka batch + MV, не point INSERT.

---

## deduplication и кворум (кластер)

На **ReplicatedMergeTree**:

- `insert_deduplicate` — дедуп блоков по fingerprint (exactly-once в определённых сценариях)
- `insert_quorum` / `insert_quorum_parallel` — ждать N реплик

Только кластер; см. `24_distributed_and_replicated.sql`.

---

## Buffer engine как альтернатива

**Buffer** engine перед MergeTree сглаживает всплески (см. [engines-overview.md](./engines-overview.md)). Минусы: риск потери в RAM, ещё один слой ops. В современных деплоях часто prefer **async_insert** на целевой таблице.

---

## Антипаттерны

1. `INSERT` одной строки в loop из приложения.
2. Случайный `PARTITION BY` → вставка заденет сотни партиций (`max_partitions_per_insert_block` спасёт ошибкой).
3. Огромный JSON без сжатия по сети.
4. Синхронный INSERT в BI для «каждого клика» MarketPulse.

---

## Проверка после настройки ingest

```sql
SELECT
    table,
    count() AS parts,
    sum(rows) AS rows
FROM system.parts
WHERE database = 'polylake' AND active
GROUP BY table
ORDER BY parts DESC;
```

```sql
SELECT event_time, query_duration_ms, written_rows, query
FROM system.query_log
WHERE type = 'QueryFinish' AND query_kind = 'Insert'
ORDER BY event_time DESC
LIMIT 10;
```

---

## Вопросы на собеседовании

1. Сколько parts «слишком много» для одной таблицы?
2. async_insert с wait=0 — риск?
3. Лучший формат между сервисами PolyLake?
4. Чем Native лучше JSONEachRow?
5. Как Kafka снижает давление на мелкие INSERT?
6. `max_partitions_per_insert_block` — зачем?
7. Buffer vs async_insert?
8. insert_deduplicate — когда нужен?
9. Загрузка Parquet с MinIO — engine или INSERT SELECT s3()?
10. Почему INSERT в Collapsing — всегда пара Sign +?

## Связанные документы

- [kafka-engine.md](./kafka-engine.md)
- [engines-overview.md](./engines-overview.md)
- [security-quotas.md](./security-quotas.md) — лимиты на INSERT