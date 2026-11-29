# ClickHouse — подготовка к собеседованиям (PolyLake)

Индекс документации по **ClickHouse** (колоночная СУБД для OLAP — быстрые агрегации по большим объёмам) в проекте **PolyLake**. Платформа **local-first** (всё поднимается локально): три продуктовых домена на общем стеке ClickHouse + **Apache Iceberg** (формат таблиц озера данных) + **Redpanda** (брокер с протоколом **Kafka**) + **MinIO** (объектное хранилище с S3 API).

## Домены PolyLake

| Домен | Область | Типичные сущности | Где в ClickHouse |
|-------|---------|-------------------|------------------|
| **TransitPulse** | Мобильность / такси / транзит | поездки, GPS-треки, споры, ETA | Kafka → MV → MergeTree; Collapsing / VersionedCollapsing |
| **MarketPulse** | Маркетплейс | заказы, клики, возвраты, SKU, категории | **Dictionary** (словарь — справочник для dictGet); ReplacingMergeTree; skipping bloom |
| **SensorGrid** | IoT / телеметрия | датчики, алерты, массивы измерений | Array JOIN; GraphiteMergeTree; async_insert; TTL |

Приоритет глубины в проекте: **ClickHouse ≫ Iceberg ≫ Kubernetes**. Этот раздел — основной «экзаменационный» материал.

**Сначала mental model:** [`docs/architecture/clickhouse-internals.md`](../architecture/clickhouse-internals.md).

## Как пользоваться

1. Прочитайте концепцию в `.md`.
2. Запустите соответствующий SQL из `clickhouse/sql/` против локального ClickHouse (см. Compose в корне репо).
3. Пройдите блок **Вопросы на собеседовании** в конце каждой статьи.
4. Свяжите ответ с доменом PolyLake — интервьюеры ценят продуктовый контекст.

```bash
# Пример запуска демо (Windows PowerShell, из корня репо)
docker exec -i polylake-clickhouse clickhouse-client --multiquery < clickhouse\sql\01_mergetree_basics.sql
docker exec -i polylake-clickhouse clickhouse-client --multiquery < clickhouse\sql\19_skipping_indexes.sql
```

SQL **16–27** используют базу `polylake`; **01–15** — часто `demo` (оба допустимы на стенде).

## Карта документов

### Физика, типы, ключи, запись, безопасность

| Документ | Тема | SQL-артефакт |
|----------|------|--------------|
| [architecture.md](./architecture.md) | Parts, merges, granules, sparse PK, marks, codecs | `01`, `13`, `26` |
| [data-types.md](./data-types.md) | Numeric, LowCardinality, Enum, Array/Map/Nested, Nullable, Decimal… | `18` |
| [indexes.md](./indexes.md) | PRIMARY KEY vs ORDER BY, partition, skipping indexes | `01`, `19` |
| [mutations-and-deletes.md](./mutations-and-deletes.md) | ALTER UPDATE/DELETE, lightweight DELETE, RMT tombstone, TTL | `20`, `04`–`09`, `02` |
| [inserts.md](./inserts.md) | Batching, async_insert, formats | `22` |
| [window-and-explain.md](./window-and-explain.md) | WINDOW, EXPLAIN indexes / PIPELINE | `21` |
| [security-quotas.md](./security-quotas.md) | Roles, profiles, quotas, row policies | `25` |

### Ядро хранения и движки

| Документ | Тема | SQL-артефакт |
|----------|------|--------------|
| [mergetree-family.md](./mergetree-family.md) | MergeTree*, RMT, SMT, AMT, Collapsing, VersionedCollapsing, Graphite, Replicated | `01`–`03`, `14`–`17` |
| [engines-overview.md](./engines-overview.md) | Log, Memory, Buffer, Distributed, Merge, S3, Iceberg, Null, PostgreSQL stub (заглушка — учебный federated-движок без полного стенда)… | `24` |
| [partitioning-and-keys.md](./partitioning-and-keys.md) | PARTITION BY, ORDER BY, skip indexes | `01`, `10`, `26` |
| [ttl-complete.md](./ttl-complete.md) | Все варианты TTL | `04`–`09`, `30` |
| [ttl-cold-volume.md](./ttl-cold-volume.md) | TTL TO VOLUME → cold disk (`hot_cold`/`tiered`) | `07`, `30` |

### Вычисления и ускорение запросов

| Документ | Тема | SQL-артефакт |
|----------|------|--------------|
| [materialize-views.md](./materialize-views.md) | Incremental vs Refreshable MV, State/Merge | `03` |
| [projections.md](./projections.md) | Проекции vs MV, `_part_offset` | `10` |
| [dictionaries.md](./dictionaries.md) | Словари: источники, LAYOUT, lifetime | `11` |
| [joins-and-arrays.md](./joins-and-arrays.md) | JOIN algorithms, ARRAY JOIN, map/nested | `27` |

### Интеграции и распределённость

| Документ | Тема | SQL-артефакт |
|----------|------|--------------|
| [kafka-engine.md](./kafka-engine.md) | Kafka engine + MV pipeline | `12` |
| [iceberg-read.md](./iceberg-read.md) | iceberg() / Iceberg engine, MinIO/S3 | — |
| [keeper-and-replication.md](./keeper-and-replication.md) | Keeper, ReplicatedMergeTree, шарды | `24` |

### Операционка и собеседования

| Документ | Тема | SQL-артефакт |
|----------|------|--------------|
| [system-tables.md](./system-tables.md) | system.parts, merges, query_log… | `13` |
| [backups.md](./backups.md) | BACKUP/RESTORE, incremental, S3 | `23` |
| [settings-and-profiles.md](./settings-and-profiles.md) | settings, users.xml profiles | `25` |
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
| [30_ttl_to_cold_volume.sql](../../clickhouse/sql/30_ttl_to_cold_volume.sql) | Aged data → `disk_name=cold` via MATERIALIZE TTL |
| [datavault/](../../clickhouse/sql/datavault/) | Data Vault 2.0 TransitPulse (hub/link/sat) |
| [marts/01_iceberg_snapshot_marts.sql](../../clickhouse/sql/marts/01_iceberg_snapshot_marts.sql) | Staging/marts для snapshot reload + Metabase |
| [08_ttl_recompress.sql](../../clickhouse/sql/08_ttl_recompress.sql) | TTL RECOMPRESS |
| [09_ttl_column.sql](../../clickhouse/sql/09_ttl_column.sql) | Column-level TTL |
| [10_projections.sql](../../clickhouse/sql/10_projections.sql) | Projections |
| [11_dictionaries.sql](../../clickhouse/sql/11_dictionaries.sql) | Dictionaries (MarketPulse SKU) |
| [12_kafka_pipeline.sql](../../clickhouse/sql/12_kafka_pipeline.sql) | Kafka + MV (TransitPulse) |
| [13_system_tables_playbook.sql](../../clickhouse/sql/13_system_tables_playbook.sql) | Debugging playbook |
| [14_collapsing_mergetree.sql](../../clickhouse/sql/14_collapsing_mergetree.sql) | CollapsingMergeTree |
| [15_summing_mergetree.sql](../../clickhouse/sql/15_summing_mergetree.sql) | SummingMergeTree |
| [16_versioned_collapsing.sql](../../clickhouse/sql/16_versioned_collapsing.sql) | VersionedCollapsingMergeTree |
| [17_graphite_mergetree.sql](../../clickhouse/sql/17_graphite_mergetree.sql) | GraphiteMergeTree |
| [18_data_types_demo.sql](../../clickhouse/sql/18_data_types_demo.sql) | Типы данных PolyLake |
| [19_skipping_indexes.sql](../../clickhouse/sql/19_skipping_indexes.sql) | minmax, bloom, ngrambf |
| [20_mutations_lightweight_delete.sql](../../clickhouse/sql/20_mutations_lightweight_delete.sql) | Mutations, lightweight DELETE, soft delete |
| [21_window_explain.sql](../../clickhouse/sql/21_window_explain.sql) | WINDOW + EXPLAIN |
| [22_async_inserts.sql](../../clickhouse/sql/22_async_inserts.sql) | async_insert, JSONEachRow |
| [23_backup_restore.sql](../../clickhouse/sql/23_backup_restore.sql) | BACKUP/RESTORE (S3/Disk) |
| [24_distributed_and_replicated.sql](../../clickhouse/sql/24_distributed_and_replicated.sql) | Distributed / RMT (`CLUSTER ONLY`) |
| [25_roles_quotas.sql](../../clickhouse/sql/25_roles_quotas.sql) | RBAC (ролевой контроль доступа), quotas (квоты), row policies (политики строк) |
| [26_partitions_attach_detach.sql](../../clickhouse/sql/26_partitions_attach_detach.sql) | DETACH/ATTACH PARTITION |
| [27_joins_array_join.sql](../../clickhouse/sql/27_joins_array_join.sql) | JOIN + ARRAY JOIN |

## Матрица покрытия тем (topic → files → status)

| Тема | Документы | SQL | Статус |
|------|-----------|-----|--------|
| Parts / merges / granules / codecs | architecture.md | 01, 13, 26 | ✅ |
| Типы данных | data-types.md | 18 | ✅ |
| PK / ORDER BY / partition / skip indexes | indexes.md, partitioning-and-keys.md | 01, 19, 10 | ✅ |
| Мутации и удаления | mutations-and-deletes.md, ttl-complete.md | 20, 04–09, 02 | ✅ |
| INSERT / formats / async | inserts.md | 22, 12 | ✅ |
| WINDOW / EXPLAIN | window-and-explain.md | 21, 01 | ✅ |
| Roles / quotas / row policies | security-quotas.md, settings-and-profiles.md | 25 | ✅ |
| MergeTree-семейство + Graphite + VersionedCollapsing | mergetree-family.md | 01–03, 14–17 | ✅ |
| Distributed / Replicated / Iceberg / S3 / Buffer… | engines-overview.md, keeper-and-replication.md | 24 | ✅ |
| BACKUP/RESTORE | backups.md | 23 | ✅ |
| JOIN / ARRAY JOIN | joins-and-arrays.md | 27, 18 | ✅ |
| Партиции ATTACH/DETACH | partitioning-and-keys.md, architecture.md | 26 | ✅ |

## Типичная архитектура горячего пути

**hot path** (горячий путь — свежие события в Kafka и MergeTree за секунды) отделён от **cold path** (холодный путь — история и сверка через озеро Iceberg на MinIO). На схеме ниже — **projection** (проекция — альтернативная раскладка внутри MergeTree) и Dictionary.

```
События домена
    │
    ▼
  Kafka topic (топик — именованный поток сообщений)
    │
    ▼
ClickHouse Kafka Engine table  ──MV──►  MergeTree / AggregatingMergeTree
                                              │
                    ┌─────────────────────────┼─────────────────────────┐
                    ▼                         ▼                         ▼
             Projections              Dictionaries                 TTL tiers
             (альт. ORDER BY)         (SKU/категории)           (hot→cold→delete)
```

**Cold path**: writers (Spark) → Iceberg на MinIO → `iceberg()` / Iceberg engine в ClickHouse для ad-hoc и сверки.

## Чеклист перед собеседованием

- [ ] Объяснить разницу PRIMARY KEY и sorting key (`ORDER BY`)
- [ ] Описать part → merge → granule и зачем батчинг
- [ ] Кодеки LZ4 vs ZSTD vs DoubleDelta/Gorilla
- [ ] Назвать skipping indexes: minmax, set, bloom, ngrambf, tokenbf
- [ ] Сравнить mutation, lightweight DELETE, Replacing tombstone, TTL
- [ ] async_insert и риск `wait_for_async_insert=0`
- [ ] WINDOW vs GROUP BY; EXPLAIN indexes
- [ ] Roles / profiles / quotas / row policies
- [ ] Назвать 6+ движков семейства MergeTree и когда какой
- [ ] GraphiteMergeTree vs AMT для SensorGrid
- [ ] Distributed vs Replicated vs shard
- [ ] Описать все варианты TTL и когда они срабатывают (на merge)
- [ ] Incremental MV vs Refreshable MV vs Projection
- [ ] Exactly-once caveats у Kafka engine
- [ ] Playbook: `system.parts` → `merges` → `mutations` → `query_log`
- [ ] Привести пример из TransitPulse / MarketPulse / SensorGrid

## Связанные разделы репозитория

- `docs/` — общая карта технологий PolyLake
- `clickhouse/` — конфиги, SQL, словари
- `docker-compose.yml` — локальный ClickHouse + Keeper + MinIO + Kafka
- Iceberg / Kubernetes — соседние папки `docs/` (см. PROJECT_MAP)

---

*PolyLake · ClickHouse interview track · SQL 01–27 · полное покрытие базового собеса.*
