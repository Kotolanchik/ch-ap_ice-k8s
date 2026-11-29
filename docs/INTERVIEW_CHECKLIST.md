# Чеклист собеседования — PolyLake / ClickHouse / Iceberg / Kubernetes

Материал для подготовки к техническим интервью. Отмечай личную уверенность отдельно от статуса покрытия в репо.

## Условные обозначения статуса в репозитории

| Маркер | Значение |
|--------|----------|
| **✅** | **Покрыто:** есть статья в `docs/` **и** исполняемый артефакт (SQL / манифест / job) |
| **🟡** | **Заготовка:** док + stub (заглушка — каркас без полного e2e; нужен внешний Spark/полный кластер) |
| **❌** | **Нет в репо** |

Индексы: [ClickHouse](clickhouse/README.md) · [Iceberg](iceberg/README.md) · [Kubernetes](kubernetes/README.md) · [PROJECT_MAP](PROJECT_MAP.md).

**Учебный план (порядок изучения + лабы):** [`study-plan/README.md`](study-plan/README.md) · линейный трек [`study-plan/TRACK.md`](study-plan/TRACK.md). Этот чеклист — «что знать»; study-plan — «в каком порядке и какие файлы открыть».

**Домены (имена продуктов):** **TransitPulse** (мобильность), **MarketPulse** (маркетплейс), **SensorGrid** (IoT).

---

## ClickHouse (колоночная OLAP-СУБД)

### Архитектура и типы

| Тема | Статус | Документ | Демо |
|------|--------|----------|------|
| Parts, merges, granules, sparse index, codecs | ✅ | [architecture.md](clickhouse/architecture.md) | `01`, `13`, `26` |
| Типы: LC, Enum, Array/Map/Nested, JSON, Nullable, Decimal, DateTime64 | ✅ | [data-types.md](clickhouse/data-types.md) | [`18_data_types_demo.sql`](../clickhouse/sql/18_data_types_demo.sql) |
| PK / ORDER BY / partition / skipping indexes | ✅ | [indexes.md](clickhouse/indexes.md), [partitioning-and-keys.md](clickhouse/partitioning-and-keys.md) | `01`, [`19`](../clickhouse/sql/19_skipping_indexes.sql) |

### Семейство MergeTree

| Тема | Статус | Документ | Демо |
|------|--------|----------|------|
| MergeTree | ✅ | [mergetree-family.md](clickhouse/mergetree-family.md) | [`01`](../clickhouse/sql/01_mergetree_basics.sql) |
| ReplacingMergeTree | ✅ | mergetree-family | [`02`](../clickhouse/sql/02_replacing_mergetree.sql) |
| AggregatingMergeTree + MV | ✅ | mergetree-family, [materialize-views.md](clickhouse/materialize-views.md) | [`03`](../clickhouse/sql/03_aggregating_mergetree_mv.sql) |
| SummingMergeTree | ✅ | mergetree-family | [`15`](../clickhouse/sql/15_summing_mergetree.sql) |
| CollapsingMergeTree | ✅ | mergetree-family | [`14`](../clickhouse/sql/14_collapsing_mergetree.sql) |
| VersionedCollapsingMergeTree | ✅ | mergetree-family | [`16`](../clickhouse/sql/16_versioned_collapsing.sql) |
| GraphiteMergeTree | ✅ | mergetree-family | [`17`](../clickhouse/sql/17_graphite_mergetree.sql) |
| Replicated* + Keeper | ✅ | [keeper-and-replication.md](clickhouse/keeper-and-replication.md) | [`24`](../clickhouse/sql/24_distributed_and_replicated.sql) (cluster DDL) + Compose |
| Прочие движки (Distributed, Buffer, Log, S3, Iceberg, PG…) | ✅ | [engines-overview.md](clickhouse/engines-overview.md) | `24` (+ stub (заглушка) в тексте) |

### TTL, мутации, партиции

| Тема | Статус | Документ | Демо |
|------|--------|----------|------|
| TTL DELETE / WHERE / GROUP BY SET / TO DISK / RECOMPRESS / column | ✅ | [ttl-complete.md](clickhouse/ttl-complete.md) | `04`–`09` |
| Mutations vs lightweight delete vs `is_deleted` | ✅ | [mutations-and-deletes.md](clickhouse/mutations-and-deletes.md) | [`20`](../clickhouse/sql/20_mutations_lightweight_delete.sql) |
| ATTACH / DETACH / DROP / MOVE PARTITION | ✅ | partitioning-and-keys, architecture | [`26`](../clickhouse/sql/26_partitions_attach_detach.sql) |

### MV, проекции, словари, запросы

| Тема | Статус | Документ | Демо |
|------|--------|----------|------|
| Incremental / Refreshable MV | ✅ | [materialize-views.md](clickhouse/materialize-views.md) | `03` |
| Projections | ✅ | [projections.md](clickhouse/projections.md) | [`10`](../clickhouse/sql/10_projections.sql) |
| Dictionaries | ✅ | [dictionaries.md](clickhouse/dictionaries.md) | [`11`](../clickhouse/sql/11_dictionaries.sql) |
| JOIN / ARRAY JOIN | ✅ | [joins-and-arrays.md](clickhouse/joins-and-arrays.md) | [`27`](../clickhouse/sql/27_joins_array_join.sql) |
| WINDOW / EXPLAIN | ✅ | [window-and-explain.md](clickhouse/window-and-explain.md) | [`21`](../clickhouse/sql/21_window_explain.sql) |
| INSERT / async_insert / formats | ✅ | [inserts.md](clickhouse/inserts.md) | [`22`](../clickhouse/sql/22_async_inserts.sql) |

### Интеграции и ops

| Тема | Статус | Документ | Демо |
|------|--------|----------|------|
| Kafka engine + MV | ✅ | [kafka-engine.md](clickhouse/kafka-engine.md) | [`12`](../clickhouse/sql/12_kafka_pipeline.sql) |
| Iceberg read из CH | 🟡 | [iceberg-read.md](clickhouse/iceberg-read.md) | нужен заполненный warehouse |
| system.* / monitoring | ✅ | [system-tables.md](clickhouse/system-tables.md), [monitoring.md](clickhouse/monitoring.md) | [`13`](../clickhouse/sql/13_system_tables_playbook.sql) |
| BACKUP / RESTORE | ✅ | [backups.md](clickhouse/backups.md) | [`23`](../clickhouse/sql/23_backup_restore.sql) |
| Roles / quotas / profiles | ✅ | [security-quotas.md](clickhouse/security-quotas.md), [settings-and-profiles.md](clickhouse/settings-and-profiles.md) | [`25`](../clickhouse/sql/25_roles_quotas.sql) |

**Практика:** Compose → smoke (дымовая проверка) → `01`–`03` → один TTL → `19`/`20` → объяснить MV vs Projection на TransitPulse / MarketPulse.

---

## Apache Iceberg (табличный формат озера данных)

| Тема | Статус | Документ | Демо |
|------|--------|----------|------|
| Intro / зачем Iceberg | ✅ | [overview.md](iceberg/overview.md) | `01`–`03` |
| Architecture (metadata layers) | ✅ | [architecture.md](iceberg/architecture.md) | [`11`](../lakehouse/sql/iceberg/11_metadata_tables.sql) |
| Catalogs (REST, HMS, Glue) | ✅ | [catalog.md](iceberg/catalog.md) | [`rest-catalog.env.example`](../lakehouse/catalogs/rest-catalog.env.example) |
| First table | ✅ | [first-table.md](iceberg/first-table.md) | `01` |
| ACID / concurrency | ✅ | [acid-transactions.md](iceberg/acid-transactions.md), [concurrency-and-isolation.md](iceberg/concurrency-and-isolation.md) | [`12`](../lakehouse/sql/iceberg/12_acid_concurrency_notes.sql) |
| CoW (Copy-on-Write — копия при записи) vs MoR (Merge-on-Read — слияние при чтении) | ✅ | [row-level-updates.md](iceberg/row-level-updates.md) | [`07`](../lakehouse/sql/iceberg/07_cow_mor_updates.sql) |
| Schema evolution | ✅ | [schema-evolution.md](iceberg/schema-evolution.md) | [`04`](../lakehouse/sql/iceberg/04_schema_evolution_demo.sql) |
| Partitioning / evolution | ✅ | [partition-evolution.md](iceberg/partition-evolution.md) | [`06`](../lakehouse/sql/iceberg/06_partitioning_evolution.sql) |
| Clustering / Z-order | ✅ | [clustering-zorder.md](iceberg/clustering-zorder.md) | [`10`](../lakehouse/sql/iceberg/10_clustering_zorder.sql) |
| Time travel (чтение на момент в прошлом) / rollback | ✅ | [time-travel.md](iceberg/time-travel.md) | [`05`](../lakehouse/sql/iceberg/05_time_travel_demo.sql) |
| Branching & tagging | ✅ | [branching-tagging.md](iceberg/branching-tagging.md) | [`08`](../lakehouse/sql/iceberg/08_branching_tagging.sql) |
| Metadata tables | ✅ | [metadata-tables.md](iceberg/metadata-tables.md) | `11` |
| maintenance (обслуживание — регулярные работы по компактации и очистке) | ✅ | [compaction-and-maintenance.md](iceberg/compaction-and-maintenance.md) | [`09`](../lakehouse/sql/iceberg/09_maintenance.sql) + Spark stub (заглушка) |
| Spark / Flink ecosystem | 🟡 | [spark-integration.md](iceberg/spark-integration.md) | job stub (заглушка; нет полного Spark-кластера) |
| Trino | 🟡 | [trino-integration.md](iceberg/trino-integration.md) | `iceberg.properties` |
| ClickHouse ↔ Iceberg | 🟡 | [clickhouse-iceberg.md](iceberg/clickhouse-iceberg.md) | doc + CH iceberg-read |
| File formats | ✅ | [file-formats.md](iceberg/file-formats.md) | DDL |
| Use cases по доменам | ✅ | [use-cases-by-domain.md](iceberg/use-cases-by-domain.md) | `01`–`03` |

**Практика:** нарисовать metadata chain → schema evolution MarketPulse → hot path (горячий путь — ClickHouse) vs cold path (холодный путь — Iceberg) для SensorGrid.

---

## Kubernetes (оркестрация контейнеров)

| Тема | Статус | Документ | Артефакт |
|------|--------|----------|----------|
| Docker basics → K8s | ✅ | [docker-basics.md](kubernetes/docker-basics.md) | — |
| kind bootstrap (первичная инициализация кластера) | ✅ | [kind-local.md](kubernetes/kind-local.md) | [`k8s/kind/`](../k8s/kind/) |
| Pods / Deployments | ✅ | [pods-deployments.md](kubernetes/pods-deployments.md) | core manifests |
| StatefulSet (stateful-контроллер) + PVC (PersistentVolumeClaim — постоянный том) | ✅ | [statefulset.md](kubernetes/statefulset.md), [volumes-pvs.md](kubernetes/volumes-pvs.md) | [`statefulset-clickhouse.yaml`](../k8s/manifests/statefulset-clickhouse.yaml) |
| Services / Ingress (входной HTTP(S)-трафик) | ✅ | [services-ingress.md](kubernetes/services-ingress.md) | [`ingress.yaml`](../k8s/manifests/ingress.yaml) |
| ConfigMap / Secret | ✅ | [configmaps-secrets.md](kubernetes/configmaps-secrets.md) | [`configmap-clickhouse.yaml`](../k8s/manifests/configmap-clickhouse.yaml) |
| Secrets management (SOPS/ESO) | 🟡 | [secrets-management.md](kubernetes/secrets-management.md) | концепт + local Secret |
| Jobs / CronJobs | ✅ | [jobs-cronjobs.md](kubernetes/jobs-cronjobs.md) | [`cronjob-compact.yaml`](../k8s/manifests/cronjob-compact.yaml) |
| HPA (Horizontal Pod Autoscaler — автомасштаб по нагрузке) / resources | ✅ | [hpa-resources.md](kubernetes/hpa-resources.md) | [`hpa.yaml`](../k8s/manifests/hpa.yaml) |
| Probes (проверки живости/готовности) | ✅ | [probes.md](kubernetes/probes.md) | в CH manifests |
| RBAC (Role-Based Access Control — ролевой доступ) | ✅ | [rbac.md](kubernetes/rbac.md) | [`rbac.yaml`](../k8s/manifests/rbac.yaml) |
| NetworkPolicy | ✅ | [networking.md](kubernetes/networking.md) | [`networkpolicy.yaml`](../k8s/manifests/networkpolicy.yaml) |
| Helm | ✅ | [helm-basics.md](kubernetes/helm-basics.md) | [`k8s/helm/polylake/`](../k8s/helm/polylake/) |
| Operators | 🟡 | [operators-pattern.md](kubernetes/operators-pattern.md) | обзор без CRD install |
| Prometheus / Grafana / Loki | 🟡 | [observability.md](kubernetes/observability.md) | [`monitoring/`](../k8s/manifests/monitoring/) stub (заглушка) |
| CI GitHub Actions | ✅ | [ci-github-actions.md](kubernetes/ci-github-actions.md) | [`.github/workflows/smoke.yml`](../.github/workflows/smoke.yml) |
| Skaffold | 🟡 | [skaffold.md](kubernetes/skaffold.md) | пример в доке |
| Troubleshooting | ✅ | [troubleshooting.md](kubernetes/troubleshooting.md) | — |

---

## Потоки (Redpanda / Kafka)

| Тема | Статус | Документ | Демо |
|------|--------|----------|------|
| Topics / partitions / groups | 🟡 | [architecture/data-flow.md](architecture/data-flow.md) | Compose Redpanda |
| Kafka engine в CH | ✅ | kafka-engine.md | `12` |

---

## Архитектура и домены

| Тема | Статус | Документ |
|------|--------|----------|
| E2E overview | ✅ | [architecture/overview.md](architecture/overview.md) |
| Data flow | ✅ | [architecture/data-flow.md](architecture/data-flow.md) |
| Local-first | ✅ | [architecture/local-vs-cloud.md](architecture/local-vs-cloud.md) |
| TransitPulse / MarketPulse / SensorGrid | ✅ | [domains/](domains/README.md) |

---

## Быстрые ссылки

| Раздел | Ссылка |
|--------|--------|
| Учебный план | [study-plan/README.md](study-plan/README.md) |
| Линейный TRACK | [study-plan/TRACK.md](study-plan/TRACK.md) |
| Карта репо | [PROJECT_MAP.md](PROJECT_MAP.md) |
| ClickHouse docs | https://clickhouse.com/docs |
| Iceberg docs | https://iceberg.apache.org/ |
| Kubernetes concepts | https://kubernetes.io/docs/concepts/ |
