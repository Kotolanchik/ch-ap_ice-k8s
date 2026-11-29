# RUN_LOG — фактический прогон стенда

Дата: **2026-11-29** (локальный Windows + Docker Desktop).  
Цель: поднять Compose, smoke, SQL `01`–`27`, отметить stubs / kind.

Связано: [`START_HERE.md`](../../START_HERE.md) · [`day-to-day.md`](day-to-day.md).

---

## Окружение

| Компонент | Версия / статус |
|-----------|-----------------|
| OS | Windows 10 (build 26200), PowerShell |
| Docker Desktop | Engine **29.1.5**, Compose **v5.0.1** |
| Python | 3.11.9; `pip install -r requirements.txt` — OK (пакеты уже были) |
| kind | **не установлен** (`kind` не в PATH) |
| ClickHouse image | `clickhouse/clickhouse-server:24.8` → **24.8.14.39** |

---

## Блокер и фикс: образы MinIO

`docker pull minio/minio` / `minio/mc` → **pull access denied** (репозитории сняты с Docker Hub, ~2026-09; quay.io анонимно тоже 401).

**Фикс в репо:** `compose/docker-compose.yml` → `pgsty/silo:latest` (S3-совместимый fork: бинарь `silo`, клиент `mc`/`mcli`). То же для `k8s/manifests/minio.yaml` и Helm values.

Альтернатива: `cgr.dev/chainguard/minio` (+ `minio-client` без shell — неудобен для init-скрипта).

---

## Bootstrap / smoke

| Шаг | Результат | Комментарий |
|-----|-----------|-------------|
| `scripts/bootstrap.ps1` | ✅ (после смены образа) | MinIO/Redpanda/topics/buckets OK; первый CH HTTP wait мог не успеть |
| Buckets | ✅ | `warehouse`, `clickhouse-backups`, `raw` |
| Topics | ✅ | transitpulse.*, marketpulse.*, sensorgrid.* |
| `scripts/smoke.ps1` | ✅ | MinIO + Redpanda OK; **HTTP :8123 с хоста** на этой машине даёт empty reply (Docker Desktop / wslrelay) → smoke использует **fallback `docker exec`** |
| `generate-data.ps1 -Count 100` | ✅ | `data/out/{transitpulse,marketpulse,sensorgrid}/` |
| Spark stub | ✅ | `python lakehouse/spark/jobs/ingest_transitpulse.py` → stub exit 0 |

**Важно для Windows:** runnable путь к ClickHouse — `docker exec -i polylake-ch-01 clickhouse-client`, не обязательно HTTP с хоста.

---

## ClickHouse SQL `01`–`27` (через docker exec)

После правок демо-SQL и `graphite_rollup.xml`:

| Файл | Статус | Примечание |
|------|--------|------------|
| 01_mergetree_basics | ✅ | |
| 02_replacing_mergetree | ✅ | алиас `last_updated` (не `updated_at`) |
| 03_aggregating_mergetree_mv | ✅ | |
| 04_ttl_delete | ✅ | |
| 05_ttl_where | ✅ | |
| 06_ttl_group_by_set | ✅ | ORDER BY с префиксом под TTL GROUP BY |
| 07_ttl_to_disk_volume | ✅ | SELECT по `disk_name`/`min_time` (нет `move_ttl_info_*`) |
| 08_ttl_recompress | ✅ | `system.parts`: `min_time`/`max_time` |
| 09_ttl_column | ✅ | |
| 10_projections | ✅ | |
| 11_dictionaries | ✅ | |
| 12_kafka_pipeline | ✅ | демо без обязательного live-consume (см. файл) |
| 13_system_tables_playbook | ✅ | |
| 14_collapsing_mergetree | ✅ | |
| 15_summing_mergetree | ✅ | CTR через подзапрос (без nested aggregate) |
| 16_versioned_collapsing | ✅ | |
| 17_graphite_mergetree | ✅ | нужен `graphite_rollup.xml` + `ENGINE = GraphiteMergeTree('graphite_rollup')` |
| 18_data_types_demo | ✅ | |
| 19_skipping_indexes | ✅ | |
| 20_mutations_lightweight_delete | ✅ | `SETTINGS apply_deleted_mask = 0` |
| 21_window_explain | ✅ | `lagInFrame` вместо `lag` |
| 22_async_inserts | ✅ | JSON через `format(JSONEachRow, '...')` (не голый FORMAT в multiquery) |
| 23_backup_restore | ✅ | на этом прогоне OK |
| 24_distributed_and_replicated | ✅ | |
| 25_roles_quotas | ✅ | |
| 26_partitions_attach_detach | ✅ | |
| 27_joins_array_join | ✅ | |

**Итог:** **27 / 27 OK** (после фиксов). Первая попытка частично FAIL из‑за рестарта CH mid-run + багов в SQL.

Оговорки на будущее:

- **07 / cold disk:** `storage.xml` задаёт volume `cold`; реальный move parts зависит от политики TTL и возраста данных — смотрите `disk_name` в `system.parts`.
- **12 Kafka:** полный e2e consume нужен live-топик + раскомментированный engine-блок (если есть в файле).
- **23 BACKUP:** может упасть без прав / S3 disk — здесь прошёл.

---

## Kubernetes / kind

| Шаг | Статус |
|-----|--------|
| `kind version` | ❌ бинарь не найден |
| `kubectl apply` manifests | ⏭ пропущено (нет kind) |
| Безопасный старт завтра | установить kind → `namespace.yaml` → читать `k8s/manifests/README.md` перед apply CH |

---

## Stubs / сервисы озера (честно)

Compose v1 теперь включает `iceberg-rest` (:8181), `trino` (:8080), `spark` (:4040/:7077) рядом с MinIO/Redpanda/CH. На прогоне все три контейнера были **Up**; Python jobs в `lakehouse/spark/jobs/` остаются **stub**.

| Компонент | На прогоне |
|-----------|------------|
| `polylake-iceberg-rest` | Up (healthy) :8181 |
| `polylake-trino` | Up (healthy) :8080 |
| `polylake-spark` | Up :4040 / :7077 |
| Spark Python stubs | exit 0 (stub) |
| kind | не установлен |

---

## Что сделать руками завтра

1. Открыть [`START_HERE.md`](../../START_HERE.md) и пройти чеклист «сегодня 2–3 ч», если ещё не.
2. Повторить 2–3 SQL **самостоятельно** (`01`→`03`) через `docker exec`.
3. Отметить день в [`docs/study-plan/TRACK.md`](../study-plan/TRACK.md).
4. Установить **kind** (если нужен K8s-трек) и apply только `namespace.yaml`.
5. MinIO Console: http://127.0.0.1:9001 (`minioadmin` / `minioadmin`).
6. Если HTTP `:8123` с хоста пустой — не паниковать: используйте `docker exec` (как smoke).
