# Фаза 04 — ClickHouse: Kafka, кластер, admin, чтение Iceberg

## Цель фазы

Собрать **hot path** (горячий путь — Redpanda → CH) **Redpanda** (брокер с протоколом Kafka) → **Kafka engine** + MV → MergeTree; понять **репликацию** через **ClickHouse Keeper** и заготовки Distributed/Replicated; освоить ops-playbook (`system.*`, backup, roles/quotas); знать, как ClickHouse **читает** таблицы Iceberg (без полной глубины Iceberg — она в фазах 05–07).

## Почему эта фаза сейчас

Kafka pipeline бессмысленен без MV и MergeTree (фазы 01–03). Admin и backup нужны после того, как есть что бэкапить. Чтение Iceberg из CH — **мост** к блоку озера: сначала «как CH видит **warehouse** (хранилище таблиц озера — корневой S3-префикс)», потом «как устроен Iceberg внутри». Полный Spark-кластер в v1 не обязателен (статус 🟡).

---

## Чеклист тем

- [ ] Kafka engine table + MV pipeline, consumer groups, exactly-once caveats
- [ ] Keeper, ReplicatedMergeTree, шарды vs реплики, Distributed
- [ ] system.parts / merges / mutations / query_log / metrics
- [ ] BACKUP / RESTORE (в т.ч. S3/MinIO)
- [ ] Roles, profiles, **quota** (квота — лимит ресурсов запроса/пользователя), row policies
- [ ] Settings / profiles (users.xml)
- [ ] iceberg() / Iceberg engine — модель чтения **cold path** (холодный путь озера)
- [ ] Monitoring-обзор для интервью

---

## Точные файлы

### Документация

| Путь | Тема |
|------|------|
| [`docs/clickhouse/kafka-engine.md`](../clickhouse/kafka-engine.md) | Kafka + MV |
| [`docs/clickhouse/keeper-and-replication.md`](../clickhouse/keeper-and-replication.md) | Keeper, RMT |
| [`docs/clickhouse/engines-overview.md`](../clickhouse/engines-overview.md) | Distributed, Buffer, S3, Iceberg… |
| [`docs/clickhouse/system-tables.md`](../clickhouse/system-tables.md) | system.* |
| [`docs/clickhouse/monitoring.md`](../clickhouse/monitoring.md) | Метрики |
| [`docs/clickhouse/backups.md`](../clickhouse/backups.md) | BACKUP/RESTORE |
| [`docs/clickhouse/security-quotas.md`](../clickhouse/security-quotas.md) | RBAC CH |
| [`docs/clickhouse/settings-and-profiles.md`](../clickhouse/settings-and-profiles.md) | Settings |
| [`docs/clickhouse/iceberg-read.md`](../clickhouse/iceberg-read.md) | Чтение Iceberg из CH |
| [`docs/architecture/data-flow.md`](../architecture/data-flow.md) | Место Redpanda в потоке |
| [`clickhouse/docker/README.md`](../../clickhouse/docker/README.md) | Конфиги Keeper/кластера |

### SQL и инфраструктура

| Путь | Тема |
|------|------|
| [`clickhouse/sql/12_kafka_pipeline.sql`](../../clickhouse/sql/12_kafka_pipeline.sql) | Kafka + MV (TransitPulse) |
| [`clickhouse/sql/13_system_tables_playbook.sql`](../../clickhouse/sql/13_system_tables_playbook.sql) | Debugging playbook |
| [`clickhouse/sql/23_backup_restore.sql`](../../clickhouse/sql/23_backup_restore.sql) | BACKUP/RESTORE |
| [`clickhouse/sql/24_distributed_and_replicated.sql`](../../clickhouse/sql/24_distributed_and_replicated.sql) | Cluster DDL (`CLUSTER ONLY`) |
| [`clickhouse/sql/25_roles_quotas.sql`](../../clickhouse/sql/25_roles_quotas.sql) | Roles / quotas |
| [`compose/docker-compose.yml`](../../compose/docker-compose.yml) | Redpanda + CH + Keeper |
| `clickhouse/docker/` | XML-конфиги |

---

## Hands-on (практика)

### Упражнение A — Kafka pipeline TransitPulse

1. Убедись, что Redpanda и топики живы (**smoke** (дымовая проверка) / compose README).
2. Прочитай `kafka-engine.md`.
3. Запусти `12_kafka_pipeline.sql`.
4. При необходимости сгенерируй события:
   ```powershell
   .\scripts\generate-data.ps1 -Count 100 -Domain transitpulse
   ```
5. **Наблюдай:** данные появляются в целевой MergeTree через MV?
6. **Ответь:** где at-least-once? что будет при рестарте consumer mid-batch? как связан MV с exactly-once caveats?

### Упражнение B — System tables playbook

1. Полностью пройди `13_system_tables_playbook.sql`.
2. Составь личный порядок диагностики: «медленный SELECT» → какие 4 system-таблицы смотреть первым делом?
3. Сверь с `monitoring.md`.

### Упражнение C — Backup

1. Прочитай `backups.md`.
2. Запусти `23_backup_restore.sql` (учти бакет `clickhouse-backups` на MinIO).
3. **Ответь:** incremental backup — что копируется? куда в PolyLake кладут бэкапы?

### Упражнение D — Roles / quotas

1. `25_roles_quotas.sql` + `security-quotas.md` + `settings-and-profiles.md`.
2. **Сценарий:** аналитик MarketPulse видит только свою витрину — какой механизм (role vs row policy)?

### Упражнение E — Replication / Distributed (осознанно)

1. Прочитай `keeper-and-replication.md` и начало `24`.
2. Посмотри, как Keeper описан в Compose / `clickhouse/docker/`.
3. Если cluster DDL в `24` помечен `CLUSTER ONLY` — **не ломай** single-node стенд: разбери SQL глазами и объясни разницу shard vs replica.
4. **Ответь:** зачем Keeper, если уже есть Redpanda?

### Упражнение F — Мост к Iceberg (чтение)

1. Прочитай `iceberg-read.md` (и загляни в [`docs/iceberg/clickhouse-iceberg.md`](../iceberg/clickhouse-iceberg.md) одним глазом).
2. **Ответь:** hot CH vs `iceberg()` для SensorGrid — какой запрос куда? статус 🟡: что нужно, чтобы демо стало ✅?

---

## Продуктовые сценарии

| Домен | Сценарий |
|-------|----------|
| **TransitPulse** | Канонический Kafka → MV → trips; мониторинг лагов consumer |
| **MarketPulse** | Отдельный consumer group на clicks; quota на тяжёлые ad-hoc |
| **SensorGrid** | Высокий ingest → async_insert (фаза 03) + backup политики; cold читаем через Iceberg |

---

## Self-check / вопросы к интервью

1. Схема Kafka engine + MV end-to-end.
2. Почему «exactly-once» в этом пайплайне обычно преувеличение?
3. Реплика vs шард; роль Keeper.
4. Playbook: parts → merges → mutations → query_log.
5. BACKUP на S3: что должно быть настроено в CH?
6. Разница profile, role, quota, row policy.
7. Когда читать Iceberg из CH, а когда оставить Trino/Spark?

---

## Exit criteria

- [ ] Понял и (по возможности) прогнал `12`; можешь объяснить pipeline без SQL перед глазами
- [ ] Прогнал `13`, `23`, `25`; разобрал `24` концептуально
- [ ] Назвал 6+ system-таблиц с назначением
- [ ] Объяснил Keeper одной минутой
- [ ] Сформулировал роль `iceberg-read` как мост к фазам 05–07
- [ ] Чеклист ClickHouse в [`INTERVIEW_CHECKLIST.md`](../INTERVIEW_CHECKLIST.md) отмечен на ≥70% личной уверенности

**Следующая фаза:** [`05-iceberg-foundations.md`](05-iceberg-foundations.md) — уже с пониманием, зачем озеру отдельный table format.
