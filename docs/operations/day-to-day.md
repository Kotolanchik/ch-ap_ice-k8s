# Day-to-day (повседневная эксплуатация) — операции

Практические команды для стенда PolyLake. Язык команд — **PowerShell** там, где это удобно на Windows; `docker`/`kubectl` одинаковы. Все пути — от **корня репозитория**.

Домены продукта (имена не переводим): **TransitPulse** (мобильность), **MarketPulse** (маркетплейс), **SensorGrid** (IoT-телеметрия).

---

## 1. bootstrap (первичный запуск) / старт стека

### Compose (основной путь v1)

**Docker Compose** — запуск нескольких контейнеров по одному YAML.

```powershell
# Один раз: зависимости Python (генераторы)
python -m pip install -r requirements.txt

# Создаёт compose/.env при отсутствии, поднимает сервисы, ждёт health,
# создаёт Kafka-топики, догоняет minio-init
.\scripts\bootstrap.ps1

# Проверка (smoke — дымовая проверка стека)
.\scripts\smoke.ps1
```

Эквивалент вручную:

```powershell
Copy-Item compose\.env.example compose\.env -ErrorAction SilentlyContinue
docker compose -f compose/docker-compose.yml --env-file compose/.env up -d
docker compose -f compose/docker-compose.yml --env-file compose/.env ps
```

Второй узел ClickHouse (профиль **`ha`** (high availability — отказоустойчивая демо-пара узлов)):

```powershell
docker compose -f compose/docker-compose.yml --env-file compose/.env --profile ha up -d
```

Остановка:

```powershell
docker compose -f compose/docker-compose.yml --env-file compose/.env down
# + удалить named volumes (данные пропадут):
# docker compose -f compose/docker-compose.yml down -v
```

**Сервисы Compose (имена контейнеров):**

| Сервис | Контейнер | Host-порты (по умолчанию) |
|--------|-----------|---------------------------|
| MinIO | `polylake-minio` | S3 **9000**, Console **9001** |
| Redpanda | `polylake-redpanda` | Kafka **9092**, Admin **9644**, Proxy **8082**, Schema **8081** |
| ClickHouse Keeper | `polylake-keeper-01` | **9181** |
| ClickHouse-01 | `polylake-ch-01` | HTTP **8123**, native **9002** (внутри контейнера :9000) |
| ClickHouse-02 | `polylake-ch-02` | только с `--profile ha`: HTTP **8124**, native **9003** |

Native ClickHouse на хосте сдвинут на **9002**, чтобы не конфликтовать с MinIO **:9000**.

В Compose **нет** Iceberg REST Catalog, Spark и Trino — см. разделы 6–8.

### kind (учебный Kubernetes)

**kind** (Kubernetes IN Docker) — локальный кластер K8s в Docker. **Не** заменяйте Compose «на автомате»: те же host-порты (9000, 8123, 9092…) могут конфликтовать, если оба стека подняты сразу.

```powershell
kind create cluster --config k8s/kind/cluster.yaml
kubectl cluster-info --context kind-polylake

kubectl apply -f k8s/manifests/namespace.yaml
kubectl apply -f k8s/manifests/minio.yaml
kubectl apply -f k8s/manifests/redpanda.yaml
kubectl apply -f k8s/manifests/clickhouse.yaml
```

Подробности и **когда не apply** конфликтные манифесты ClickHouse — раздел 9 и [`k8s/README.md`](../../k8s/README.md).

---

## 2. ClickHouse

**ClickHouse** — колоночная СУБД для **OLAP** (Online Analytical Processing — быстрые агрегации). Пользователь `default`, пароль пустой (только local; см. `clickhouse/docker/users.d`).

### Клиент через docker exec

```powershell
# Интерактивно
docker exec -it polylake-ch-01 clickhouse-client

# Однострочный запрос
docker exec polylake-ch-01 clickhouse-client -q "SELECT version()"
```

### Прогон `clickhouse/sql/*.sql`

```powershell
Get-Content clickhouse\sql\01_mergetree_basics.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery

# Плейбук system.*
Get-Content clickhouse\sql\13_system_tables_playbook.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery
```

HTTP с хоста:

```powershell
curl.exe "http://127.0.0.1:8123/ping"
curl.exe "http://127.0.0.1:8123/?query=SELECT%201"
curl.exe "http://127.0.0.1:8123/" --data-binary "@clickhouse/sql/01_mergetree_basics.sql"
```

Native с хоста (если установлен `clickhouse-client`): порт **9002**, не 9000.

### Быстрый peek system tables

```powershell
docker exec polylake-ch-01 clickhouse-client -q "
SELECT database, table, sum(rows) AS rows, formatReadableSize(sum(bytes_on_disk)) AS disk
FROM system.parts WHERE active GROUP BY 1,2 ORDER BY rows DESC LIMIT 20
"
```

Индекс SQL и оговорки (Kafka-блок, BACKUP): [`clickhouse/README.md`](../../clickhouse/README.md).

После правок XML в `clickhouse/docker/config.d` или `users.d`:

```powershell
docker compose -f compose/docker-compose.yml --env-file compose/.env up -d --force-recreate clickhouse-01
```

---

## 3. MinIO

**MinIO** — object storage с API, совместимым с **S3** (Simple Storage Service).

| Что | Значение |
|-----|----------|
| Console (Web UI) | http://127.0.0.1:9001 |
| S3 API | http://127.0.0.1:9000 |
| Логин / пароль | `minioadmin` / `minioadmin` (из `compose/.env.example`) |

### Бакеты (создаёт `minio-init`)

| Bucket | Назначение |
|--------|------------|
| `warehouse` | Iceberg **warehouse** (хранилище таблиц — корневой S3-префикс; данные + metadata) |
| `clickhouse-backups` | BACKUP ClickHouse |
| `raw` | Сырые выгрузки / landing |

Проверка списка (через образ `mc` — MinIO Client):

```powershell
# Образ minio/mc снят с Docker Hub (2026-09); используем pgsty/silo (внутри есть mc)
docker run --rm --network polylake --entrypoint /bin/sh pgsty/silo:latest `
  -c "mc alias set local http://minio:9000 minioadmin minioadmin && mc ls local"
# или открыть Console: http://127.0.0.1:9001
```

Практичнее открыть Console → Buckets → `warehouse` и смотреть префиксы вроде `transitpulse/`, `marketpulse/`, `sensorgrid/` **после** появления реальных Iceberg-таблиц.

### Имя warehouse в **stub** (заглушках) vs Compose

В Compose бакет называется **`warehouse`**.  
В `lakehouse/catalogs/rest-catalog.env.example` и docs часто фигурирует **`s3://polylake-warehouse/`**.

Когда подключите REST Catalog / Spark / Trino, **согласуйте** одно имя: либо создайте бакет `polylake-warehouse`, либо в ENV укажите `WAREHOUSE=s3://warehouse/`. Сейчас bootstrap создаёт только `warehouse`.

---

## 4. Kafka / Redpanda

**Redpanda** — брокер сообщений с протоколом **Kafka** (без ZooKeeper). CLI внутри контейнера: **`rpk`**.

Топики, которые создаёт `scripts/bootstrap.ps1`:

- `transitpulse.trips`, `transitpulse.vehicles`
- `marketpulse.orders`, `marketpulse.prices`
- `sensorgrid.telemetry`, `sensorgrid.alerts`

```powershell
# Список
docker exec polylake-redpanda rpk topic list --brokers redpanda:9092

# Описать топик
docker exec polylake-redpanda rpk topic describe transitpulse.trips --brokers redpanda:9092

# Продьюс одной строки (smoke)
echo '{"trip_id":"t1","status":"completed"}' |
  docker exec -i polylake-redpanda rpk topic produce transitpulse.trips --brokers redpanda:9092

# Консьюм с начала (Ctrl+C чтобы выйти)
docker exec -it polylake-redpanda rpk topic consume transitpulse.trips --brokers redpanda:9092 -o start -n 5
```

С хоста bootstrap-адрес: `127.0.0.1:9092` (`KAFKA_BOOTSTRAP` в `.env`).

Пайплайн Kafka Engine в ClickHouse: `clickhouse/sql/12_kafka_pipeline.sql` (блок `ENGINE = Kafka` по умолчанию закомментирован — раскомментируйте при живом Redpanda).

---

## 5. Генераторы данных

Генераторы пишут **на диск** (JSON/CSV). Streaming в Kafka / upload в MinIO — helpers в `data/generators/common.py` (`produce_kafka`, `upload_to_minio`); **CLI `run_all.py` их не включает** — только файлы.

```powershell
# Обёртка
.\scripts\generate-data.ps1 -Domain all -Count 100 -Out data/out

# Напрямую
python data/generators/run_all.py --domain transitpulse --count 50 --out data/out --seed 42
```

| Выход | Назначение |
|-------|------------|
| `data/out/` | Результат прогона (в `.gitignore`) |
| `data/seeds/` | Маленькие **seed** (фикстуры) в git — демо офлайн без генератора |

Streaming-режима «вечный цикл → Kafka» в репозитории **нет**: для шины используйте `rpk topic produce` или свои скрипты поверх `produce_kafka`.

---

## 6. Iceberg **catalog** (каталог — реестр таблиц) (REST) и ENV

**Apache Iceberg** — открытый табличный формат озера: данные в Parquet/ORC на object storage, версионируемые **snapshot** (снимок — версия таблицы).  
**REST Catalog** — HTTP-сервис имён таблиц и атомарных commit указателя на metadata.

### Что есть сейчас

Файл [`lakehouse/catalogs/rest-catalog.env.example`](../../lakehouse/catalogs/rest-catalog.env.example) — **шаблон**, не живой сервис:

| Переменная | Смысл |
|------------|--------|
| `CATALOG_URI` | URL REST Catalog (`http://localhost:8181/` с хоста; `http://iceberg-rest:8181/` в сети Docker/K8s) |
| `WAREHOUSE` | Корневой S3 URI таблиц (`s3://…`) |
| `S3_ENDPOINT` | MinIO (`http://localhost:9000` / `http://minio:9000`) |
| `S3_PATH_STYLE_ACCESS` | Path-style для MinIO (обязательно `true`) |
| `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` | Ключи MinIO |
| `ICEBERG_NS_*` | Логические namespaces доменов |

### Как пользоваться

```powershell
Copy-Item lakehouse\catalogs\rest-catalog.env.example lakehouse\catalogs\rest-catalog.env
# Отредактируйте WAREHOUSE под реальный бакет (warehouse vs polylake-warehouse)
# Не коммитьте rest-catalog.env
```

**Сервиса `iceberg-rest` в Compose пока нет.** Когда добавите (отдельный контейнер / **chart** (чарт Helm)):

1. Выставьте `CATALOG_URI` на его DNS.
2. Spark: раскомментируйте блок `spark.sql.catalog.polylake.*` в ENV / `spark-defaults.conf` (см. комментарии в example).
3. Trino: смонтируйте [`lakehouse/trino/catalog/iceberg.properties`](../../lakehouse/trino/catalog/iceberg.properties) в `etc/catalog/` контейнера Trino.
4. DDL: `lakehouse/sql/iceberg/01_*.sql` … `12_*.sql` через Spark SQL или Trino.

Теория: [`docs/iceberg/catalog.md`](../iceberg/catalog.md), hands-on: [`docs/iceberg/first-table.md`](../iceberg/first-table.md).

---

## 7. Spark jobs (**stub** — заглушка без кластера)

Папка [`lakehouse/spark/jobs/`](../../lakehouse/spark/) — **scaffold** (каркас — заготовка под будущий ETL), не готовый ETL-кластер.

| Файл | Назначение | Ожидания |
|------|------------|----------|
| `ingest_transitpulse.py` | Ingest landing → `transitpulse.trips` (+ опциональный MERGE) | Env `LANDING_URI`, `APPLY_CORRECTIONS`; `build_spark()` → `NotImplementedError` |
| `compact_sensorgrid.py` | `rewrite_data_files` + `expire_snapshots` для telemetry | Env `SENSORGRID_TABLE`, `EXPIRE_RETAIN_LAST`, catalog/S3 из ENV |
| `expire_transitpulse_snapshots.py` | Длинный retention expire для trips | Env `TRANSITPULSE_TABLE`, `EXPIRE_RETAIN_LAST`, `EXPIRE_OLDER_THAN` |

Запуск stub **без** PySpark (проверяет каркас, exit 0):

```powershell
python lakehouse/spark/jobs/ingest_transitpulse.py
python lakehouse/spark/jobs/compact_sensorgrid.py
python lakehouse/spark/jobs/expire_transitpulse_snapshots.py
```

Когда появится PySpark + Iceberg runtime (и REST Catalog + MinIO):

1. Раскомментируйте / реализуйте `build_spark()` (шаблон в `compact_sensorgrid.py`).
2. Загрузите переменные из `rest-catalog.env`.
3. Пример идеи submit:

```powershell
# Иллюстрация — точные packages/версия сверяйте с вашим Spark
$env:CATALOG_URI = "http://localhost:8181/"
$env:WAREHOUSE = "s3://warehouse/"
$env:S3_ENDPOINT = "http://localhost:9000"
$env:AWS_ACCESS_KEY_ID = "minioadmin"
$env:AWS_SECRET_ACCESS_KEY = "minioadmin"
# spark-submit --packages org.apache.iceberg:iceberg-spark-runtime-3.5_2.12:<ver> `
#   lakehouse/spark/jobs/compact_sensorgrid.py
```

В kind CronJob (`k8s/manifests/cronjob-compact.yaml`) ссылается на образ **`polylake/spark-jobs`** — это **заглушка**, образа в репо нет.

Роли Spark vs Trino: [`spark-vs-trino.md`](spark-vs-trino.md).

---

## 8. Trino

**Trino** — распределённый SQL-движок для **интерактивных** запросов к разным источникам (в т.ч. Iceberg).

### Что есть в репо

Только файл каталога: [`lakehouse/trino/catalog/iceberg.properties`](../../lakehouse/trino/catalog/iceberg.properties).

Ключевые свойства (имена зависят от версии Trino — сверяйте docs):

- `connector.name=iceberg`
- `iceberg.catalog.type=rest` + `iceberg.rest-catalog.uri=http://iceberg-rest:8181`
- S3/MinIO: `fs.native-s3.enabled=true`, `s3.endpoint=http://minio:9000`, path-style, ключи `minioadmin`

### Как подключить (когда Trino появится)

1. Добавьте сервис Trino в Compose или **Deployment** (деплой stateless-нагрузки) в kind.
2. Смонтируйте `iceberg.properties` в `etc/catalog/iceberg.properties` (имя файла = имя каталога в SQL: `iceberg`).
3. Убедитесь, что DNS `iceberg-rest` и `minio` резолвятся из сети Trino.
4. CLI / UI → запросы:

```sql
SHOW CATALOGS;
SHOW SCHEMAS FROM iceberg;
SHOW TABLES FROM iceberg.transitpulse;

-- Пример после DDL из lakehouse/sql/iceberg/
SELECT trip_id, fare_cents, status
FROM iceberg.transitpulse.trips
WHERE trip_start_ts >= TIMESTAMP '2026-11-01'
LIMIT 20;

SELECT device_id, avg(value) AS avg_v
FROM iceberg.sensorgrid.telemetry
WHERE event_ts >= TIMESTAMP '2026-11-29'
GROUP BY 1
ORDER BY 2 DESC
LIMIT 20;
```

Сейчас в Compose Trino **не** поднят; **Ingress** (вход HTTP в кластер) в K8s указывает на бэкенд `trino` как учебную заглушку. Теория: [`docs/iceberg/trino-integration.md`](../iceberg/trino-integration.md).

---

## 9. Kubernetes: правка **manifest** (манифестов) и apply

Рабочий каталог: [`k8s/`](../../k8s/README.md).

### Workflow правки

1. Откройте нужный YAML в `k8s/manifests/` (или шаблон в `k8s/helm/polylake/templates/`).
2. Меняйте ресурсы / порты / labels осознанно — NodePort’ы согласованы с `k8s/kind/cluster.yaml`.
3. Примените **точечно**, не «всё подряд» вслепую.

```powershell
# Пример: правка MinIO → apply одного файла
kubectl apply -f k8s/manifests/minio.yaml
kubectl -n polylake get pods,svc,pvc   # PVC (PersistentVolumeClaim — заявка на том)
kubectl -n polylake rollout status deploy/minio   # имя объекта смотрите в YAML
```

### Helm

**Chart** (чарт — пакет шаблонов Helm) [`k8s/helm/polylake`](../../k8s/helm/polylake/README.md) **не** деплоит MinIO / ClickHouse / Redpanda — только **namespace** (пространство имён) и опциональные CronJob / **HPA** (автомасштабирование подов) / **Ingress**.

```powershell
helm upgrade --install polylake k8s/helm/polylake -n polylake --create-namespace
# После правки values (параметров chart).yaml:
helm upgrade --install polylake k8s/helm/polylake -n polylake
```

Платформенные workload’ы — через **manifests**.

### Когда НЕ применять конфликтующие манифесты ClickHouse

Есть **два** демо-варианта одного сервиса:

| Вариант | Файлы |
|---------|--------|
| A — монолит | `clickhouse.yaml` |
| B — split | `configmap-clickhouse.yaml` + **`statefulset-clickhouse.yaml`** (**StatefulSet** — стабильные имена подов и тома) |

**Не применяйте A и B одновременно** — разные имена объектов, но дублирование смысла, портов/ресурсов и путаница на интервью/отладке. Выберите один путь.

Также:

- `ingress.yaml` — только после Ingress Controller; бэкенд Trino — stub.
- `hpa.yaml` — нужен metrics-server; часть целей **Deployment** (деплоев) ещё нет в репо.
- `cronjob-compact.yaml` — нужен **RBAC** (роли и права API) + образ-заглушка `polylake/spark-jobs`.

---

## 10. **smoke** (дымовая проверка) — скрипты

[`scripts/smoke.ps1`](../../scripts/smoke.ps1) / `smoke.sh` проверяют:

1. MinIO `http://127.0.0.1:9000/minio/health/live`
2. Redpanda `rpk cluster health` в контейнере
3. ClickHouse `GET /ping` → `Ok.`
4. ClickHouse `SELECT 1` по HTTP

```powershell
.\scripts\smoke.ps1
# exit 0 = PASSED; иначе число упавших проверок
```

CI (лёгкий, без полного стека): [`.github/workflows/smoke.yml`](../../.github/workflows/smoke.yml) — `py_compile` генераторов + `docker compose config`.

Makefile-алиасы (bash/pwsh через make): `make up`, `make bootstrap`, `make smoke`, `make generate` — см. корневой `Makefile` (часть целей тянет `.env.example` напрямую).

---

## Типичный день разработки (Compose)

1. `.\scripts\bootstrap.ps1` (если стек не поднят) → `.\scripts\smoke.ps1`
2. Прогнать нужный `clickhouse/sql/NN_*.sql`
3. При необходимости — `.\scripts\generate-data.ps1`, заглянуть в MinIO Console / `rpk topic list`
4. Изучать Iceberg SQL / stubs без ожидания e2e Spark/Trino, пока catalog не добавлен в Compose
5. Kind — отдельная сессия для практики K8s (лучше погасить Compose или сменить порты)

Дальше по ролям compute: [`spark-vs-trino.md`](spark-vs-trino.md).
