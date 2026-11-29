# Чеклист собеседования — PolyLake / ClickHouse / Iceberg / Kubernetes

Материал для подготовки к техническим интервью по стеку репозитория. Отмечай уверенность по каждому пункту.

## Условные обозначения статуса

| Маркер | Значение |
|--------|----------|
| **✅** | **Покрыто:** есть статья в `docs/` **и** исполняемый артефакт (SQL, манифест, job) в репо |
| **🟡** | **Заготовка:** есть документация или skeleton без полноценного end-to-end демо |
| **❌** | **Нет в репо:** тему нужно дописать или взять только из внешних источников |

Общая карта репозитория: [`PROJECT_MAP.md`](PROJECT_MAP.md). Индексы разделов: [ClickHouse](clickhouse/README.md) · [Iceberg](iceberg/README.md) · [Kubernetes](kubernetes/README.md).

---

## ClickHouse (колоночная OLAP-СУБД)

### Семейство MergeTree (движки таблиц)

| Тема | Статус | Документ | Демо |
|------|--------|----------|------|
| MergeTree: `PARTITION BY`, `ORDER BY` | ✅ | [partitioning-and-keys.md](clickhouse/partitioning-and-keys.md), [mergetree-family.md](clickhouse/mergetree-family.md) | [`clickhouse/sql/01_mergetree_basics.sql`](../clickhouse/sql/01_mergetree_basics.sql) |
| ReplacingMergeTree (RMT — дедуп при merge) | ✅ | [mergetree-family.md](clickhouse/mergetree-family.md) | [`02_replacing_mergetree.sql`](../clickhouse/sql/02_replacing_mergetree.sql) |
| AggregatingMergeTree + MV | ✅ | [mergetree-family.md](clickhouse/mergetree-family.md), [materialize-views.md](clickhouse/materialize-views.md) | [`03_aggregating_mergetree_mv.sql`](../clickhouse/sql/03_aggregating_mergetree_mv.sql) |
| CollapsingMergeTree | ✅ | [mergetree-family.md](clickhouse/mergetree-family.md) | [`14_collapsing_mergetree.sql`](../clickhouse/sql/14_collapsing_mergetree.sql) |
| SummingMergeTree | ✅ | [mergetree-family.md](clickhouse/mergetree-family.md) | [`15_summing_mergetree.sql`](../clickhouse/sql/15_summing_mergetree.sql) |
| Прочие движки (Log, Buffer, Distributed…) | 🟡 | [engines-overview.md](clickhouse/engines-overview.md) | — |
| ReplicatedMergeTree + Keeper | 🟡 | [keeper-and-replication.md](clickhouse/keeper-and-replication.md) | Compose: 2× CH + Keeper (см. `compose/`) |

### TTL (Time To Live — политики срока жизни данных)

| Тема | Статус | Документ | Демо |
|------|--------|----------|------|
| Обзор всех вариантов TTL | ✅ | [ttl-complete.md](clickhouse/ttl-complete.md) | `04`–`09` |
| TTL DELETE | ✅ | [ttl-complete.md](clickhouse/ttl-complete.md) | [`04_ttl_delete.sql`](../clickhouse/sql/04_ttl_delete.sql) |
| TTL WHERE | ✅ | [ttl-complete.md](clickhouse/ttl-complete.md) | [`05_ttl_where.sql`](../clickhouse/sql/05_ttl_where.sql) |
| TTL GROUP BY … SET (rollup) | ✅ | [ttl-complete.md](clickhouse/ttl-complete.md) | [`06_ttl_group_by_set.sql`](../clickhouse/sql/06_ttl_group_by_set.sql) |
| TTL TO DISK / TO VOLUME (hot→cold) | ✅ | [ttl-complete.md](clickhouse/ttl-complete.md) | [`07_ttl_to_disk_volume.sql`](../clickhouse/sql/07_ttl_to_disk_volume.sql) |
| TTL RECOMPRESS | ✅ | [ttl-complete.md](clickhouse/ttl-complete.md) | [`08_ttl_recompress.sql`](../clickhouse/sql/08_ttl_recompress.sql) |
| Column-level TTL | ✅ | [ttl-complete.md](clickhouse/ttl-complete.md) | [`09_ttl_column.sql`](../clickhouse/sql/09_ttl_column.sql) |
| Связь с **SensorGrid** (горячая телеметрия vs архив) | ✅ | [domains/sensorgrid.md](domains/sensorgrid.md) | seeds + TTL SQL |

### Materialized Views (MV) и проекции

| Тема | Статус | Документ | Демо |
|------|--------|----------|------|
| Incremental / Refreshable MV | ✅ | [materialize-views.md](clickhouse/materialize-views.md) | [`03_aggregating_mergetree_mv.sql`](../clickhouse/sql/03_aggregating_mergetree_mv.sql) |
| Projections | ✅ | [projections.md](clickhouse/projections.md) | [`10_projections.sql`](../clickhouse/sql/10_projections.sql) |

### Словари, JOIN, потоки

| Тема | Статус | Документ | Демо |
|------|--------|----------|------|
| Dictionaries (`dictGet`, layouts) | ✅ | [dictionaries.md](clickhouse/dictionaries.md) | [`11_dictionaries.sql`](../clickhouse/sql/11_dictionaries.sql) |
| JOIN и ARRAY JOIN | 🟡 | [joins-and-arrays.md](clickhouse/joins-and-arrays.md) | — |
| Kafka engine + MV pipeline | ✅ | [kafka-engine.md](clickhouse/kafka-engine.md) | [`12_kafka_pipeline.sql`](../clickhouse/sql/12_kafka_pipeline.sql) |
| Чтение Iceberg из CH | 🟡 | [iceberg-read.md](clickhouse/iceberg-read.md) | [`lakehouse/sql/iceberg/`](../lakehouse/sql/iceberg/) |

### Эксплуатация и интервью-«playbook»

| Тема | Статус | Документ | Демо |
|------|--------|----------|------|
| `system.*` таблицы, merges, query_log | ✅ | [system-tables.md](clickhouse/system-tables.md), [monitoring.md](clickhouse/monitoring.md) | [`13_system_tables_playbook.sql`](../clickhouse/sql/13_system_tables_playbook.sql) |
| Backup / RESTORE | 🟡 | [backups.md](clickhouse/backups.md) | — |
| Settings и profiles | 🟡 | [settings-and-profiles.md](clickhouse/settings-and-profiles.md) | — |

**Практика руками (ClickHouse):**

- [ ] Поднять Compose и пройти [`scripts/smoke.ps1`](../scripts/smoke.ps1) / `smoke.sh`
- [ ] Выполнить `01`–`03` и объяснить `ORDER BY` vs PRIMARY KEY
- [ ] Пройти один TTL-скрипт и сказать, когда срабатывает merge
- [ ] Объяснить MV vs Projection на примере TransitPulse / MarketPulse

---

## Apache Iceberg (табличный формат озера данных)

### Фундамент

| Тема | Статус | Документ | Демо |
|------|--------|----------|------|
| Table format vs file format | ✅ | [overview.md](iceberg/overview.md) | — |
| Catalogs (REST, HMS, Nessie, Glue) | ✅ | [catalog.md](iceberg/catalog.md) | [`lakehouse/catalogs/rest-catalog.env.example`](../lakehouse/catalogs/rest-catalog.env.example) |
| Parquet / ORC / Avro | 🟡 | [file-formats.md](iceberg/file-formats.md) | — |
| Optimistic concurrency | 🟡 | [concurrency-and-isolation.md](iceberg/concurrency-and-isolation.md) | — |

### Эволюция и снимки (snapshots)

| Тема | Статус | Документ | Демо |
|------|--------|----------|------|
| Schema evolution | ✅ | [schema-evolution.md](iceberg/schema-evolution.md) | [`lakehouse/sql/iceberg/04_schema_evolution_demo.sql`](../lakehouse/sql/iceberg/04_schema_evolution_demo.sql) |
| Partition / hidden partitioning | ✅ | [partition-evolution.md](iceberg/partition-evolution.md) | DDL `01`–`03` |
| Time travel, snapshots | ✅ | [time-travel.md](iceberg/time-travel.md) | [`05_time_travel_demo.sql`](../lakehouse/sql/iceberg/05_time_travel_demo.sql) |
| Branches & tags | 🟡 | [branching-tagging.md](iceberg/branching-tagging.md) | — |

### Запись, обслуживание, интеграции

| Тема | Статус | Документ | Демо |
|------|--------|----------|------|
| MoR vs CoW, row-level deletes | 🟡 | [row-level-updates.md](iceberg/row-level-updates.md) | — |
| Compaction & maintenance | 🟡 | [compaction-and-maintenance.md](iceberg/compaction-and-maintenance.md) | stub [`compact_sensorgrid.py`](../lakehouse/spark/jobs/compact_sensorgrid.py) |
| Spark integration | 🟡 | [spark-integration.md](iceberg/spark-integration.md) | stub [`ingest_transitpulse.py`](../lakehouse/spark/jobs/ingest_transitpulse.py) |
| Trino connector | 🟡 | [trino-integration.md](iceberg/trino-integration.md) | [`iceberg.properties`](../lakehouse/trino/catalog/iceberg.properties) |
| ClickHouse ↔ Iceberg | 🟡 | [clickhouse-iceberg.md](iceberg/clickhouse-iceberg.md), [clickhouse/iceberg-read.md](clickhouse/iceberg-read.md) | — |
| DDL по доменам | ✅ | [use-cases-by-domain.md](iceberg/use-cases-by-domain.md) | [`01_create_transitpulse.sql`](../lakehouse/sql/iceberg/01_create_transitpulse.sql) … `03` |

**Практика руками (Iceberg):**

- [ ] Нарисовать цепочку: data file → manifest → snapshot → catalog pointer
- [ ] Показать schema evolution на MarketPulse без полного rewrite файлов
- [ ] Объяснить hot (ClickHouse) vs cold (Iceberg) для SensorGrid

---

## Kubernetes (оркестрация контейнеров)

| Тема | Статус | Документ | Артефакт K8s |
|------|--------|----------|--------------|
| kind — локальный кластер | 🟡 | [kind-local.md](kubernetes/kind-local.md) | [`k8s/kind/`](../k8s/kind/) |
| Pods / Deployments / StatefulSet | 🟡 | [pods-deployments.md](kubernetes/pods-deployments.md) | manifests skeleton |
| Services / Ingress | 🟡 | [services-ingress.md](kubernetes/services-ingress.md) | — |
| ConfigMaps / Secrets | 🟡 | [configmaps-secrets.md](kubernetes/configmaps-secrets.md) | — |
| PVC / StorageClass / volumes | 🟡 | [volumes-pvs.md](kubernetes/volumes-pvs.md) | — |
| HPA / requests & limits | 🟡 | [hpa-resources.md](kubernetes/hpa-resources.md) | — |
| Jobs / CronJobs (compaction) | 🟡 | [jobs-cronjobs.md](kubernetes/jobs-cronjobs.md) | — |
| RBAC | 🟡 | [rbac.md](kubernetes/rbac.md) | — |
| Helm | 🟡 | [helm-basics.md](kubernetes/helm-basics.md) | [`k8s/helm/polylake/`](../k8s/helm/polylake/) |
| Operators (CH, MinIO) — обзор | 🟡 | [operators-pattern.md](kubernetes/operators-pattern.md) | — |
| Observability (логи, метрики) | 🟡 | [observability.md](kubernetes/observability.md) | — |
| NetworkPolicy | 🟡 | [networking.md](kubernetes/networking.md) | — |
| Troubleshooting | 🟡 | [troubleshooting.md](kubernetes/troubleshooting.md) | — |
| Платформа: MinIO, CH, Redpanda | 🟡 | [kubernetes/README.md](kubernetes/README.md) | [`k8s/manifests/*.yaml`](../k8s/manifests/) |

**Практика руками (K8s):**

- [ ] Поднять kind по `k8s/kind/README.md`
- [ ] Объяснить liveness vs readiness для ClickHouse
- [ ] Сказать, почему compaction Iceberg — CronJob с `concurrencyPolicy: Forbid`

---

## Потоковая доставка (Redpanda / Kafka API)

| Тема | Статус | Документ | Демо |
|------|--------|----------|------|
| Topics, partitions, consumer groups | 🟡 | [architecture/data-flow.md](architecture/data-flow.md) | Compose: Redpanda |
| Kafka engine в ClickHouse | ✅ | [kafka-engine.md](clickhouse/kafka-engine.md) | [`12_kafka_pipeline.sql`](../clickhouse/sql/12_kafka_pipeline.sql) |
| At-least-once и идемпотентные вставки | 🟡 | [architecture/data-flow.md](architecture/data-flow.md) | — |

---

## Архитектура и домены (для «storytelling» на интервью)

| Тема | Статус | Документ |
|------|--------|----------|
| E2E-диаграмма платформы | ✅ | [architecture/overview.md](architecture/overview.md) |
| Kafka → Iceberg / ClickHouse | ✅ | [architecture/data-flow.md](architecture/data-flow.md) |
| Local-first, без облака в v1 | ✅ | [architecture/local-vs-cloud.md](architecture/local-vs-cloud.md) |
| **TransitPulse** (мобильность) | ✅ | [domains/transitpulse.md](domains/transitpulse.md) |
| **MarketPulse** (маркетплейс) | ✅ | [domains/marketpulse.md](domains/marketpulse.md) |
| **SensorGrid** (IoT) | ✅ | [domains/sensorgrid.md](domains/sensorgrid.md) |

---

## Быстрые ссылки

| Раздел | Ссылка |
|--------|--------|
| Карта репозитория | [PROJECT_MAP.md](PROJECT_MAP.md) |
| Официальная документация CH | https://clickhouse.com/docs |
| Официальная документация Iceberg | https://iceberg.apache.org/ |
| Концепции Kubernetes | https://kubernetes.io/docs/concepts/ |