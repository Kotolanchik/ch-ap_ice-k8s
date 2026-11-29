# ClickHouse ↔ Apache Iceberg в PolyLake

Подробный разбор чтения Iceberg из ClickHouse — в **[docs/clickhouse/iceberg-read.md](../clickhouse/iceberg-read.md)**. Этот файл — мост: роль CH в архитектуре, паттерны и interview angles.

---

## Роли слоёв

| Слой | Роль в PolyLake |
|------|-----------------|
| Iceberg @ MinIO | **System of record** (источник истины — полная история в lake), cold+warm history, schema evolution, time travel |
| ClickHouse MergeTree | **System of serve** (слой отдачи — низкая задержка дашбордов): низкая latency, MV, инкрементальные агрегаты |
| Kafka/Redpanda | Буфер событий для hot path |

Два паттерна часто живут вместе:

1. **Hot path:** events → Kafka → CH (`Kafka` engine / MV → MergeTree).
2. **Lake path:** events → Spark → Iceberg; CH читает Iceberg **или** ETL из lake в MergeTree.

---

## Как ClickHouse читает Iceberg (кратко)

В современных версиях CH поддерживает:

- table function / engine для Iceberg;
- доступ к object storage (S3/MinIO);
- интеграцию с catalog (зависит от версии: REST/HMS и т.д.).

Типичная идея:

```sql
-- иллюстративно; точный синтаксис — в docs/clickhouse/iceberg-read.md
SELECT count()
FROM iceberg('http://minio:9000/polylake-warehouse/...', 'key', 'secret');
```

или через именованный disk/catalog и `Engine = Iceberg`.

**Важно знать на собесе:**

- CH historically **сильнее как reader/OLAP**, а не как primary Iceberg writer.
- Writes в lake лучше Spark/Flink; CH — витрины и lake-scan.
- Поддержка delete files / MoR / сложных transforms зависит от версии — проверяйте release notes.

---

## Паттерны по доменам

### TransitPulse
- Hot: последние 7–30 дней поездок в ReplacingMergeTree (коррекции по версии).
- Lake: полный `trips` + GPS в Iceberg; споры → time travel в Trino/Spark, не обязательно в CH.
- CH может периодически `INSERT INTO trips_hist SELECT * FROM iceberg(...)` для локальных тяжёлых join.

### MarketPulse
- Клики/заказы: Kafka → CH Summing/Aggregating MV для realtime dashboard.
- Iceberg `orders` — финансовый source of record; CH витрина rebuild из lake при расхождении.

### SensorGrid
- Сырая телеметрия в Iceberg (дешево, долго).
- CH хранит downsampled / AggregatingMergeTree за горячее окно.
- Прямой scan Iceberg из CH — для редких forensic запросов, не для каждую секунду UI.

---

## Когда НЕ читать Iceberg напрямую из CH

1. UI с p99 < 100ms на произвольных фильтрах по сырой телеметрии.
2. Тяжёлый MoR без compaction — CH/reader может деградировать.
3. Нет стабильного catalog endpoint в сети K8s (DNS/NetworkPolicy).

Тогда: pre-aggregate в MergeTree, lake оставить для batch.

---

## Сетевой контур на Kubernetes

```
ClickHouse pods  →  MinIO (S3 API)
                 →  Iceberg REST catalog (если catalog-based)
Spark jobs       →  тот же MinIO + catalog
Trino            →  тот же MinIO + catalog
```

NetworkPolicies: см. `docs/kubernetes/networking.md`. Секреты ключей MinIO — `configmaps-secrets.md`.

---

## Interview Q&A

**Q: Заменяет ли Iceberg MergeTree?**  
A: Нет. Разные слои: lake ACID table format vs колоночная СУБД с репликацией/MV/TTL.

**Q: Можно ли TTL Iceberg как TTL CH?**  
A: В Iceberg — expire snapshots / drop partition / delete; семантика другая, нет CH `TTL ... TO DISK`.

**Q: Как доказать консистентность lake vs CH?**  
A: Сверка `count/sum` за день: Trino/Spark по snapshot vs CH за тот же `event_date`; алерт на drift.

**Дальше:** обязательно прочитайте [../clickhouse/iceberg-read.md](../clickhouse/iceberg-read.md) и SQL-демо в `clickhouse/sql/`, когда они появятся в репо.
