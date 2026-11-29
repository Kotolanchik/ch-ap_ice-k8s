# Фаза 07 — Iceberg: maintenance (обслуживание), движки, интеграция с ClickHouse

## Цель фазы

Закрыть эксплуатацию озера: **compaction** (компактация — объединение мелких файлов), **expire snapshots** (истечение снимков), **orphan file removal** (удаление файлов-сирот); понять роли **Spark** / **Trino** / **ClickHouse** как writers/readers; связать **stub** (заглушка) jobs репозитория с будущим **CronJob** (задание по расписанию) в Kubernetes (фаза 08).

## Почему эта фаза сейчас

**Maintenance** (обслуживание — регулярные работы по компактации и очистке) имеет смысл только после snapshots, deletes и partitioning (фаза 06): иначе непонятно, *что* expire удаляет и *зачем* rewrite data files. Интеграции — вишенка: ты уже знаешь и CH, и Iceberg. K8s CronJob `compact` ссылается на эти jobs — сначала смысл job, потом **manifest** (манифест — YAML-описание ресурса).

---

## Чеклист тем

- [ ] **compaction** (компактация) / rewrite data files
- [ ] Expire snapshots + retain last N / older than
- [ ] Remove orphan files (осторожность!)
- [ ] Spark jobs stubs в репо: ingest, compact, expire
- [ ] Trino как SQL-движок над Iceberg
- [ ] ClickHouse ↔ Iceberg (чтение, сверка hot/cold)
- [ ] Use cases по доменам — финальная сборка **cold path** (холодный путь озера)

---

## Точные файлы

### Документация

| Путь | Тема |
|------|------|
| [`docs/iceberg/compaction-and-maintenance.md`](../iceberg/compaction-and-maintenance.md) | Maintenance (обслуживание) |
| [`docs/iceberg/spark-integration.md`](../iceberg/spark-integration.md) | Spark |
| [`docs/iceberg/trino-integration.md`](../iceberg/trino-integration.md) | Trino |
| [`docs/iceberg/clickhouse-iceberg.md`](../iceberg/clickhouse-iceberg.md) | CH ↔ Iceberg |
| [`docs/clickhouse/iceberg-read.md`](../clickhouse/iceberg-read.md) | Повтор моста чтения |
| [`docs/iceberg/use-cases-by-domain.md`](../iceberg/use-cases-by-domain.md) | Домены |
| [`lakehouse/README.md`](../../lakehouse/README.md) | Обзор артефактов |

### SQL / jobs / configs

| Путь | Тема |
|------|------|
| [`lakehouse/sql/iceberg/09_maintenance.sql`](../../lakehouse/sql/iceberg/09_maintenance.sql) | rewrite / expire SQL |
| [`lakehouse/spark/jobs/ingest_transitpulse.py`](../../lakehouse/spark/jobs/ingest_transitpulse.py) | Stub ingest TransitPulse |
| [`lakehouse/spark/jobs/compact_sensorgrid.py`](../../lakehouse/spark/jobs/compact_sensorgrid.py) | Stub compact + expire telemetry |
| [`lakehouse/spark/jobs/expire_transitpulse_snapshots.py`](../../lakehouse/spark/jobs/expire_transitpulse_snapshots.py) | Stub expire trips |
| [`lakehouse/trino/catalog/iceberg.properties`](../../lakehouse/trino/catalog/iceberg.properties) | Trino |
| [`lakehouse/catalogs/rest-catalog.env.example`](../../lakehouse/catalogs/rest-catalog.env.example) | Catalog ENV |
| [`k8s/manifests/cronjob-compact.yaml`](../../k8s/manifests/cronjob-compact.yaml) | Куда «приземлится» compact (превью фазы 08) |

---

## Hands-on (практика)

### Упражнение A — Maintenance SQL (обслуживание)

1. `compaction-and-maintenance.md` + `09_maintenance.sql`.
2. **Ответь:**
   - что делает rewrite/compaction для маленьких файлов SensorGrid?
   - expire snapshots vs remove orphan — порядок и риск «удалить нужное»?
3. Свяжи с time travel: после агрессивного expire какие AS OF пропадут?

### Упражнение B — Читаем stub jobs

Открой три Python-job'а. Для каждого выпиши:

| Job | Домен | Операции (по коду/комментариям) | Что нужно для реального запуска (🟡) |
|-----|-------|----------------------------------|--------------------------------------|
| ingest_transitpulse | | | |
| compact_sensorgrid | | | |
| expire_transitpulse_snapshots | | | |

**Не требуется** поднимать полный Spark, если его нет — цель: объяснить job на собеседовании.

### Упражнение C — Trino vs Spark vs CH

По статьям integrations заполни:

| Движок | Write Iceberg | Read | Типичный кейс PolyLake |
|--------|---------------|------|-------------------------|
| Spark | | | |
| Trino | | | |
| ClickHouse | | | |

### Упражнение D — Hot/cold сверка SensorGrid

Сценарий устно:

1. Hot: последние N дней в CH (TTL из фазы 02).
2. Cold: история в Iceberg.
3. Ad-hoc: `iceberg()` / Trino для месяца год назад.
4. Ночной CronJob compact (ссылка на манифест — детали apply в фазе 08).

Запиши 5–7 предложений «как на собесе».

### Упражнение E — Превью K8s

Открой `k8s/manifests/cronjob-compact.yaml`:

- Какой `concurrencyPolicy` и почему Forbid?
- Какой домен/задача подразумеваются?

Полный kind — фаза 08; здесь только связь job ↔ CronJob.

---

## Продуктовые сценарии

| Домен | Фокус maintenance |
|-------|-------------------|
| **SensorGrid** | Частый compact мелких файлов телеметрии (`compact_sensorgrid.py`) |
| **TransitPulse** | Expire старых snapshots после стабилизации ingest (`expire_transitpulse_snapshots.py`) |
| **MarketPulse** | Реже rewrite после массовых MERGE возвратов; чтение Trino для finance |

---

## Self-check / вопросы к интервью

1. Зачем compaction, если S3 «безлимитен»?
2. Почему expire snapshots влияет на time travel?
3. Орphan files — откуда берутся и чем опасен слепой delete?
4. Кто writer в PolyLake v1 (факт репо: stubs) vs целевая картина?
5. Когда ClickHouse читает Iceberg, а когда нет смысла?
6. Как maintenance попадает в Kubernetes?

---

## Exit criteria

- [ ] Объясняешь compact / expire / orphan без статьи перед глазами
- [ ] Разобрал `09_maintenance.sql` и три spark jobs
- [ ] Есть устный рассказ hot CH ↔ cold Iceberg для SensorGrid
- [ ] Таблица Spark/Trino/CH заполнена
- [ ] Открывал `cronjob-compact.yaml` и понимаешь связь
- [ ] Iceberg-раздел в INTERVIEW_CHECKLIST отмечен на большую часть тем

**Следующая фаза:** [`08-kubernetes-platform.md`](08-kubernetes-platform.md)
