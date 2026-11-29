# RUN_LOG — фактический лог прогонов стенда

Журнал того, что **реально** поднимали и проверяли на локальной машине (не теория).  
Формат: дата → команда / проверка → результат.

Легенда статусов: ✅ пройдено · ❌ провал · ⏭ пропущено / не применимо · ⚪ stub (заглушка — каркас без полной реализации)

---

## 2026-11-29 (повтор) — полный SQL matrix + multi-node battery + lakehouse

Повторная честная проверка после HA up. Стек уже был поднят (`docker ps` — все healthy).

### `docker ps` (подтверждено)

| Контейнер | Статус | Host-порты |
|-----------|--------|------------|
| `polylake-minio` | healthy | 9000–9001 |
| `polylake-redpanda` | healthy | 9092, 9644, 8081–8082 |
| `polylake-keeper-01` | healthy | 9181 |
| `polylake-ch-01` | healthy | 8123, 9002 |
| `polylake-ch-02` | healthy | 8124, 9003 |
| `polylake-iceberg-rest` | healthy | 8181 |
| `polylake-trino` | healthy | 8080 |
| `polylake-spark` | up (keep-alive) | 4040, 7077 |

### Multi-node ClickHouse — что именно доказано

| Проверка | Результат | Доказательство |
|----------|-----------|----------------|
| `system.clusters` cluster `polylake` | ✅ | shard 1, 2 replicas: `clickhouse-01` + `clickhouse-02` (с обеих нод) |
| `system.macros` | ✅ | ch-01: `replica=clickhouse-01`, `shard=01`; ch-02: `replica=clickhouse-02`, `shard=01` |
| Keeper / `system.zookeeper` с **обеих** нод | ✅ | видны `/`, `/clickhouse`, `/keeper` (tables/sessions/task_queue) |
| `CREATE … ReplicatedMergeTree ON CLUSTER polylake` | ✅ | таблица `polylake.ha_verify_rmt` |
| `CREATE … Distributed ON CLUSTER` | ✅ | `polylake.ha_verify_dist` |
| INSERT на ch-01 → count на ch-02 | ✅ | insert 3 rows; после ~3s `ch-02_rmt count()=3` |
| Distributed SELECT с обеих нод | ✅ | `count()=3`, `sum(fare)=450.75` на ch-01 и ch-02 |
| `system.replicas` | ✅ | `total_replicas=2`, `active_replicas=2`, `absolute_delay=0` на обеих нодах |
| `24_distributed_and_replicated.sql` local-блок на **обеих** нодах | ✅ | exit 0; CLUSTER-блок в файле **закомментирован** — RMT/Dist проверены отдельно (`ha_verify_*`) |
| Spot SQL на ch-02: `01`–`03`, `04` TTL, `13` system | ✅ | все exit 0 (локальные таблицы на ноде-2, не репликация этих demo) |

**Не доказано в этом прогоне:** failover (kill одной ноды), multi-shard (у нас 1 shard / 2 replicas), quorum insert settings, сетевой partition, ON CLUSTER DDL из самого файла `24` (нужно раскомментировать блок).

### Полная матрица `clickhouse/sql/*.sql` → `polylake-ch-01`

Команда: `Get-Content … -Raw | docker exec -i polylake-ch-01 clickhouse-client --multiquery`

| Файл | Статус | Примечание |
|------|--------|------------|
| `01_mergetree_basics.sql` | ✅ | + spot ch-02 ✅ |
| `02_replacing_mergetree.sql` | ✅ | + spot ch-02 ✅ |
| `03_aggregating_mergetree_mv.sql` | ✅ | + spot ch-02 ✅ |
| `04_ttl_delete.sql` | ✅ | + spot ch-02 ✅ |
| `05_ttl_where.sql` | ✅ | |
| `06_ttl_group_by_set.sql` | ✅ | |
| `07_ttl_to_disk_volume.sql` | ✅ | проходит; multi-disk policy — учебный сценарий, не отдельный cold disk e2e |
| `08_ttl_recompress.sql` | ✅ | |
| `09_ttl_column.sql` | ✅ | |
| `10_projections.sql` | ✅ | |
| `11_dictionaries.sql` | ✅ | |
| `12_kafka_pipeline.sql` | ✅ | exit 0 на стенде с Redpanda; полный consume e2e не снимали отдельно |
| `13_system_tables_playbook.sql` | ✅ | + spot ch-02 ✅ |
| `14_collapsing_mergetree.sql` | ✅ | |
| `15_summing_mergetree.sql` | ✅ | |
| `16_versioned_collapsing.sql` | ✅ | |
| `17_graphite_mergetree.sql` | ✅ | |
| `18_data_types_demo.sql` | ✅ | |
| `19_skipping_indexes.sql` | ✅ | |
| `20_mutations_lightweight_delete.sql` | ✅ | |
| `21_window_explain.sql` | ✅ | |
| `22_async_inserts.sql` | ✅ | |
| `23_backup_restore.sql` | ✅ | exit 0; полный restore-цикл S3 не валидировали отдельно |
| `24_distributed_and_replicated.sql` | ✅ | **local-only** путь; HA RMT — см. battery выше |
| `25_roles_quotas.sql` | ✅ | |
| `26_partitions_attach_detach.sql` | ✅ | |
| `27_joins_array_join.sql` | ✅ | |

**Итого SQL:** ✅ **27/27** на ch-01 · FAIL=0.  
Однонодовые по смыслу (не требуют 2-й ноды): почти все `01`–`23`, `25`–`27`. Кластерные: `24` (частично) + ручной RMT battery.

### Lakehouse

| Проверка | Статус | Детали |
|----------|--------|--------|
| `GET http://127.0.0.1:8181/v1/config` | ✅ | JSON `defaults`/`overrides` |
| Trino `SHOW CATALOGS` | ✅ | `iceberg`, `system` |
| Trino `SHOW SCHEMAS FROM iceberg` | ✅ | `transitpulse`, `marketpulse`, … |
| Trino CREATE SCHEMA + CREATE TABLE + INSERT + SELECT | ✅ | `iceberg.transitpulse.ha_verify_trips` count=2; `marketpulse.ha_verify_orders` |
| `lakehouse/sql/iceberg/01`–`12` как файлы | ❌ / ⏭ | Spark SQL диалект (`USING iceberg`, `days()`, `bucket()`) — **не** прогонялись целиком через Trino; e2e файлов нет |
| Spark jobs `*.py` | ⚪ | stub exit 0 из контейнера `/opt/polylake/spark/jobs/` и с хоста; **нет** реального PySpark Iceberg ETL |
| ClickHouse `iceberg()` read | ❌ | `Code: 36 … Bucket or key name are invalid in S3 URI` (wiring CH↔S3/REST не закрыт) |
| kind | ⏭ | бинарь `kind` **не** в PATH; `kubectl` client есть |

### Честный ответ: «протестировали ли ВСЁ?»

**Нет.** Протестировано:

- Compose HA стек (health)
- Multi-CH: cluster, Keeper, RMT replicate insert→select, Distributed, replicas 2/2
- Все 27 ClickHouse SQL на ch-01; spot на ch-02
- REST + Trino catalog/schema/table CRUD (упрощённый)
- Spark stubs (что они stub)

**Не протестировано / не закрыто:**

- Iceberg SQL `01`–`12` end-to-end (Spark dialect)
- Реальный Spark write/read Iceberg
- ClickHouse `iceberg()` чтение warehouse
- kind / K8s apply e2e
- CH failover / multi-shard / kill-node
- Глубокий Kafka consume e2e и полный BACKUP→RESTORE цикл как отдельные сценарии

---

## 2026-11-29 — Compose lakehouse + HA ClickHouse (первый подъём)

### Команды

```powershell
# из корня репо
docker compose -f compose/docker-compose.yml --env-file compose/.env --profile ha up -d
```

Образы (проверено `docker pull`):

| Образ | Результат |
|-------|-----------|
| `pgsty/silo:latest` | ✅ MinIO + mc |
| `tabulario/iceberg-rest:1.6.0` | ✅ (`:1.6.1` — нет на Hub) |
| `trinodb/trino:435` | ✅ |
| `apache/spark:3.5.1-java17-python3` | ✅ (`bitnami/spark:*` / `latest` — нет на Hub) |

Keeper: добавлен `listen_host` `0.0.0.0` (иначе слушался только `127.0.0.1` — CH-ноды не коннектились).  
Макросы: per-node `clickhouse/docker/macros/ch-01.xml` / `ch-02.xml`.

### Как поднять HA в следующий раз

```powershell
docker compose -f compose/docker-compose.yml --env-file compose/.env --profile ha up -d
curl.exe http://127.0.0.1:8123/ping
curl.exe http://127.0.0.1:8124/ping
docker exec polylake-ch-01 clickhouse-client -q "SELECT cluster, host_name FROM system.clusters WHERE cluster='polylake'"
```
