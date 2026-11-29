# ClickHouse — подготовка к собеседованиям (PolyLake)

Индекс документации по ClickHouse для проекта **PolyLake**: local-first lakehouse с тремя доменами на общем стеке ClickHouse + Iceberg + Kafka + MinIO.

## Домены PolyLake

| Домен | Область | Типичные сущности | Где в ClickHouse |
|-------|---------|-------------------|------------------|
| **TransitPulse** | Мобильность / такси / транзит | поездки, GPS-треки, споры, ETA | Kafka → MV → MergeTree; Collapsing для статусов |
| **MarketPulse** | Marketplace | заказы, клики, возвраты, SKU, категории | Dictionaries; ReplacingMergeTree; SummingMergeTree |
| **SensorGrid** | IoT / телеметрия | датчики, алерты, массивы измерений | Array/Nested; TTL; AggregatingMergeTree |

Приоритет глубины в проекте: **ClickHouse ≫ Iceberg ≫ Kubernetes**. Этот раздел — основной «экзаменационный» материал.

## Как пользоваться

1. Прочитайте концепцию в `.md`.
2. Запустите соответствующий SQL из `clickhouse/sql/` против локального ClickHouse (см. Compose в корне репо).
3. Пройдите блок **Вопросы на собеседовании** в конце каждой статьи.
4. Свяжите ответ с доменом PolyLake — интервьюеры ценят продуктовый контекст.

```bash
# Пример запуска демо (Windows PowerShell, из корня репо)
docker exec -i polylake-clickhouse clickhouse-client --multiquery < clickhouse\sql\01_mergetree_basics.sql
```

## Карта документов

### Ядро хранения и движки

| Документ | Тема | SQL-артефакт |
|----------|------|--------------|
| [mergetree-family.md](./mergetree-family.md) | MergeTree-семейство: RMT, SMT, AMT, Collapsing, VersionedCollapsing | `01`, `02`, `03`, `14`, `15` |
| [engines-overview.md](./engines-overview.md) | Log, Memory, Buffer, Distributed, S3, URL, Null, Set, Join… | — |
| [partitioning-and-keys.md](./partitioning-and-keys.md) | PARTITION BY, ORDER BY, skip indexes | `01`, `10` |
| [ttl-complete.md](./ttl-complete.md) | Все варианты TTL | `04`–`09` |

### Вычисления и ускорение запросов

| Документ | Тема | SQL-артефакт |
|----------|------|--------------|
| [materialize-views.md](./materialize-views.md) | Incremental vs Refreshable MV, State/Merge | `03` |
| [projections.md](./projections.md) | Проекции vs MV, `_part_offset` | `10` |
| [dictionaries.md](./dictionaries.md) | Словари: источники, LAYOUT, lifetime | `11` |
| [joins-and-arrays.md](./joins-and-arrays.md) | JOIN algorithms, ARRAY JOIN, map/nested | — |

### Интеграции и распределённость

| Документ | Тема | SQL-артефакт |
|----------|------|--------------|
| [kafka-engine.md](./kafka-engine.md) | Kafka engine + MV pipeline | `12` |
| [iceberg-read.md](./iceberg-read.md) | iceberg() / Iceberg engine, MinIO/S3 | — |
| [keeper-and-replication.md](./keeper-and-replication.md) | Keeper, ReplicatedMergeTree, шарды | — |

### Операционка и собеседования

| Документ | Тема | SQL-артефакт |
|----------|------|--------------|
| [system-tables.md](./system-tables.md) | system.parts, merges, query_log… | `13` |
| [backups.md](./backups.md) | BACKUP/RESTORE, incremental, S3 | — |
| [settings-and-profiles.md](./settings-and-profiles.md) | settings, users.xml profiles | — |
| [monitoring.md](./monitoring.md) | Метрики для интервью и ops | `13` |

## Runnable SQL (`clickhouse/sql/`)

| Файл | Что демонстрирует |
|------|-------------------|
| [01_mergetree_basics.sql](../../clickhouse/sql/01_mergetree_basics.sql) | MergeTree, PARTITION/ORDER BY |
| [02_replacing_mergetree.sql](../../clickhouse/sql/02_replacing_mergetree.sql) | ReplacingMergeTree + FINAL |
| [03_aggregating_mergetree_mv.sql](../../clickhouse/sql/03_aggregating_mergetree_mv.sql) | AMT + State/Merge + MV |
| [04_ttl_delete.sql](../../clickhouse/sql/04_ttl_delete.sql) | TTL DELETE |
| [05_ttl_where.sql](../../clickhouse/sql/05_ttl_where.sql) | TTL WHERE |
| [06_ttl_group_by_set.sql](../../clickhouse/sql/06_ttl_group_by_set.sql) | TTL GROUP BY … SET |
| [07_ttl_to_disk_volume.sql](../../clickhouse/sql/07_ttl_to_disk_volume.sql) | TTL TO DISK / TO VOLUME |
| [08_ttl_recompress.sql](../../clickhouse/sql/08_ttl_recompress.sql) | TTL RECOMPRESS |
| [09_ttl_column.sql](../../clickhouse/sql/09_ttl_column.sql) | Column-level TTL |
| [10_projections.sql](../../clickhouse/sql/10_projections.sql) | Projections |
| [11_dictionaries.sql](../../clickhouse/sql/11_dictionaries.sql) | Dictionaries (MarketPulse SKU) |
| [12_kafka_pipeline.sql](../../clickhouse/sql/12_kafka_pipeline.sql) | Kafka + MV (TransitPulse) |
| [13_system_tables_playbook.sql](../../clickhouse/sql/13_system_tables_playbook.sql) | Debugging playbook |
| [14_collapsing_mergetree.sql](../../clickhouse/sql/14_collapsing_mergetree.sql) | CollapsingMergeTree |
| [15_summing_mergetree.sql](../../clickhouse/sql/15_summing_mergetree.sql) | SummingMergeTree |

## Типичная архитектура горячего пути

```
События домена
    │
    ▼
  Kafka topic
    │
    ▼
ClickHouse Kafka Engine table  ──MV──►  MergeTree / AggregatingMergeTree
                                              │
                    ┌─────────────────────────┼─────────────────────────┐
                    ▼                         ▼                         ▼
             Projections              Dictionaries                 TTL tiers
             (альт. ORDER BY)         (SKU/категории)           (hot→cold→delete)
```

Холодный путь: writers (Spark) → Iceberg на MinIO → `iceberg()` / Iceberg engine в ClickHouse для ad-hoc и сверки.

## Чеклист перед собеседованием

- [ ] Объяснить разницу PRIMARY KEY и sorting key (`ORDER BY`)
- [ ] Назвать 6 движков семейства MergeTree и когда какой
- [ ] Описать все варианты TTL и когда они срабатывают (на merge)
- [ ] Incremental MV vs Refreshable MV vs Projection
- [ ] Exactly-once caveats у Kafka engine
- [ ] Shard vs Replica vs Distributed
- [ ] Playbook: `system.parts` → `merges` → `query_log` → `processes`
- [ ] Привести пример из TransitPulse / MarketPulse / SensorGrid

## Связанные разделы репозитория

- `docs/` — общая карта технологий PolyLake
- `clickhouse/` — конфиги, SQL, словари
- `docker-compose.yml` — локальный ClickHouse + Keeper + MinIO + Kafka
- Iceberg / Kubernetes — соседние папки `docs/` (см. PROJECT_MAP)

---

*PolyLake · ClickHouse interview track · все примеры ориентированы на локальный стенд.*
