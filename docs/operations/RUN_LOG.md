# RUN_LOG — фактический лог прогонов стенда

Журнал того, что **реально** поднимали и проверяли на локальной машине (не теория).  
Формат: дата → команда / проверка → результат.

Легенда статусов: ✅ пройдено · ❌ провал · ⏭ пропущено / не применимо · ⚪ stub (заглушка — каркас без полной реализации)

---

## 2026-11-29 — curriculum platform: TTL cold, Data Vault, Airflow, Metabase, snapshot-reload

### Добавлено в репозиторий

| Компонент | Путь / как | Порты |
|-----------|------------|-------|
| TTL → cold volume | `storage.xml` policies `hot_cold`+`tiered`; SQL `07` + **`30_ttl_to_cold_volume.sql`**; docs [`ttl-cold-volume.md`](../clickhouse/ttl-cold-volume.md) | — |
| Data Vault 2.0 TransitPulse | `clickhouse/sql/datavault/` + [`docs/datavault/README.md`](../datavault/README.md) | — |
| Airflow (LocalExecutor + PG) | Compose **`--profile analytics`**; DAGs `ch_ttl_cold_monitor`, `iceberg_snapshot_to_ch_marts`, `reload_marts_from_snapshot` | **8088** (UI), **5433** (metastore) |
| Metabase | profile `analytics`; [`bi/README.md`](../../bi/README.md) | **3000** |
| Snapshot reload demo | `scripts/demo-snapshot-reload.ps1` / `.sh` → marts + Metabase URL | — |

```powershell
# TTL cold (нужен живой CH + смонтированный storage.xml)
Get-Content clickhouse\sql\30_ttl_to_cold_volume.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery

# DV2
Get-Content clickhouse\sql\datavault\01_raw_transitpulse.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery
# … 02_hubs, 03_links, 04_satellites

# Analytics stack
docker compose -f compose/docker-compose.yml --env-file compose/.env --profile analytics up -d --build

# E2E snapshot A(bad) → B(good) reload
.\scripts\demo-snapshot-reload.ps1
# → Metabase http://127.0.0.1:3000  Airflow http://127.0.0.1:8088
```

**Ожидаемые DAG ids:** `ch_ttl_cold_monitor` · `iceberg_snapshot_to_ch_marts` · `reload_marts_from_snapshot`.  
**HA не затронут:** analytics — отдельный profile; базовый `up -d` и `--profile ha` без изменений поведения.

### Evidence (локальный прогон 2026-11-29)

| Check | Result |
|-------|--------|
| `system.disks` / `storage_policies` | ✅ `cold` + `hot_cold`/`tiered` |
| `30_ttl_to_cold_volume.sql` | ✅ aged parts `disk_name=cold` (9 rows), fresh `default` (5) |
| DV `01`–`04` | ✅ hubs 12/5, link 12, sat history trip-1 seed→correction |
| `demo-snapshot-reload.ps1` | ✅ A gmv=1950 → B gmv=17600; Metabase URL printed |
| Spark Iceberg multi-snapshot | ⏭/retry after UTF-8 BOM fix in `.ps1`; CH-only labels работают |

---

## 2026-11-29 (Phase 0 close) — multi-shard, quorum, ON CLUSTER, MoR→CH, kind docs

### Матрица Phase 0

| Gap | Было | Сейчас | Evidence |
|-----|------|--------|----------|
| multi-shard + quorum | ❌ 1 shard / 2 replicas only | ✅ | `remote_servers.xml`: `polylake` + `polylake_ms`; `29_multishard_and_quorum.sql` — dist city aggregates; ch-01 local city=2, ch-02 city=1; `insert_quorum=2` → `tp_quorum_rmt` count=2, replicas 2/2 |
| ON CLUSTER в `24_*.sql` | закомментирован | ✅ | `24` прогнан: `tp_trips_rmt`/`dist` count=2, `system.replicas` active=2 |
| MoR + CH `iceberg()` | UNSUPPORTED deletes | ✅ workaround | `13_mor_rewrite_for_ch.sql` (delete-file-threshold + CTAS); CH `trips`/`trips_ch_readable` count=**7** с `iceberg_engine_ignore_schema_evolution=1` |
| kind full picture без port war | частично | ✅ | `k8s/kind/README.md` + `docs/kubernetes/kind-local.md`: coexist vs full; Compose+kind рядом |
| Teacher voice | нет | ✅ | `docs/TEACHER_VOICE.md`, `.cursor/rules/teacher-voice.mdc`, CONTRIBUTING |

```powershell
Get-Content clickhouse\sql\24_distributed_and_replicated.sql -Raw | docker exec -i polylake-ch-01 clickhouse-client --multiquery
Get-Content clickhouse\sql\29_multishard_and_quorum.sql -Raw | docker exec -i polylake-ch-01 clickhouse-client --multiquery
docker exec polylake-spark bash /opt/polylake/spark/bin/run-spark-sql.sh /opt/polylake/sql/iceberg/13_mor_rewrite_for_ch.sql
docker exec polylake-ch-01 clickhouse-client --multiquery -q "SET iceberg_engine_ignore_schema_evolution=1; SELECT count() FROM iceberg('http://minio:9000/warehouse/transitpulse/trips_ch_readable/','minioadmin','minioadmin');"
```

**Ограничение лаборатории (задокументировано):** multi-shard RMT с разными `{shard}` macros на тех же 2 нодах сломал бы HA — поэтому `polylake_ms` = MergeTree local + Distributed; HA RMT остаётся на `polylake` (оба `{shard}=01`). Network partition не моделировали.

---

## 2026-11-29 (gaps closed) — Iceberg e2e + Spark ETL + CH iceberg() + kind + HA failover

### Матрица бывших gaps → сейчас

| Gap | Было | Сейчас | Evidence |
|-----|------|--------|----------|
| Iceberg SQL `01`–`12` e2e | ❌ / ⏭ | ✅ | `docker exec polylake-spark bash /opt/polylake/spark/bin/run-spark-sql.sh /opt/polylake/sql/iceberg/<file>.sql` (+ `00_seed`); все exit 0 после правок диалекта |
| Real Spark ETL jobs | ⚪ stub | ✅ | `run-job.sh ingest/compact/expire`; Trino `SELECT count(*) FROM iceberg.transitpulse.trips` → **7** после ingest |
| ClickHouse `iceberg()` | ❌ BAD_ARGUMENTS | ✅ | HTTP path-style + `minio_iceberg.xml`; `28_iceberg_read.sql` → orders=1, clicks=2. MoR trips → workaround `13_*` (см. Phase 0) |
| kind | ⏭ нет бинаря | ✅ | `winget install Kubernetes.kind`; `kind create --config k8s/kind/cluster-coexist.yaml` (hostPort из `cluster.yaml` конфликтует с Compose); apply namespace/rbac/configmap/networkpolicy |
| HA failover | не доказано | ✅ | stop `polylake-ch-02` → ch-01 `ha_failover_rmt` count=2; start → ch-01/ch-02=2 |

### Iceberg SQL (Spark 3.5.1 + Iceberg 1.6.1 + REST + MinIO `s3://warehouse/`)

Порядок: `01`→`02`→`03`→`00_seed`→`04`…`12`.  
Runner: `.\scripts\run-iceberg-sql.ps1` или вручную `run-spark-sql.sh`.

Правки диалекта под Spark: `ADD PARTITION FIELD` вместо `SET PARTITION SPEC`; `partition_summaries`; INSERT с `payment_method` после evolution; zorder CALL закомментирован.

### Spark jobs

```powershell
docker exec polylake-spark bash /opt/polylake/spark/bin/run-job.sh /opt/polylake/spark/jobs/ingest_transitpulse.py
docker exec polylake-spark bash /opt/polylake/spark/bin/run-job.sh /opt/polylake/spark/jobs/compact_sensorgrid.py
docker exec polylake-spark bash /opt/polylake/spark/bin/run-job.sh /opt/polylake/spark/jobs/expire_transitpulse_snapshots.py
docker exec polylake-trino trino --execute "SELECT count(*) FROM iceberg.transitpulse.trips"
```

### ClickHouse iceberg()

```powershell
Get-Content clickhouse\sql\28_iceberg_read.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery
```

Конфиг: `clickhouse/docker/config.d/minio_iceberg.xml`. Docs: `docs/clickhouse/iceberg-read.md`.

### kind

```powershell
winget install --id Kubernetes.kind -e --accept-package-agreements --accept-source-agreements
# Compose уже на :9000/:8123/:9092 → без hostPort:
kind create cluster --config k8s/kind/cluster-coexist.yaml
kubectl --context kind-polylake apply -f k8s/manifests/namespace.yaml
kubectl --context kind-polylake apply -f k8s/manifests/rbac.yaml,k8s/manifests/configmap-clickhouse.yaml,k8s/manifests/networkpolicy.yaml
```

`cluster.yaml` с hostPort — когда Compose **не** занимает те же порты.

### HA failover smoke

```powershell
docker stop polylake-ch-02
docker exec polylake-ch-01 clickhouse-client -q "SELECT count() FROM polylake.ha_failover_rmt"
docker start polylake-ch-02
```

Результат: во время stop ch-01 ответил count=2; после start обе ноды count=2.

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
| Failover stop ch-02 | ✅ | см. секцию gaps closed выше |

**Ранее не доказано → закрыто в Phase 0:** multi-shard (`polylake_ms`), quorum insert, ON CLUSTER из `24`. **Всё ещё не моделировали:** network partition.

### Полная матрица `clickhouse/sql/*.sql` → `polylake-ch-01`

Команда: `Get-Content … -Raw | docker exec -i polylake-ch-01 clickhouse-client --multiquery`

| Файл | Статус | Примечание |
|------|--------|------------|
| `01`–`27` | ✅ | см. предыдущий прогон; FAIL=0 |
| `28_iceberg_read.sql` | ✅ | orders/clicks path-style MinIO |

### Lakehouse (обновлено после gaps closed)

| Проверка | Статус | Детали |
|----------|--------|--------|
| `GET http://127.0.0.1:8181/v1/config` | ✅ | JSON `defaults`/`overrides` |
| Trino catalog/CRUD | ✅ | schemas + ha_verify + count trips after Spark |
| `lakehouse/sql/iceberg/01`–`12` | ✅ | Spark SQL e2e + `00_seed` |
| Spark jobs `*.py` | ✅ | real Iceberg write/maintenance |
| ClickHouse `iceberg()` | ✅ | orders/clicks; MoR trips — ограничение CH 24.8 |
| kind | ✅ | cluster + safe manifests |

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
