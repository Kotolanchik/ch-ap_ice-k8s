# ClickHouse — PolyLake

**ClickHouse** (колоночная СУБД для **OLAP** — Online Analytical Processing, быстрые агрегации по большим объёмам) — горячий аналитический слой **PolyLake**. Здесь лежат XML-конфиги для Docker Compose, **runnable** SQL-демо (`01`–`27`) и бенчмарки для подготовки к собеседованиям.

Приоритет глубины в проекте: **ClickHouse ≫ Apache Iceberg ≫ Kubernetes**. Эта папка — основной «экзаменационный» материал по движкам, TTL, MV, словарям, Kafka-пайплайну и операционке.

**Статус:** SQL и бенчмарки рассчитаны на локальный Compose (`polylake-ch-01`); конфиги `docker/` монтируются в контейнеры. Часть скриптов имеет **оговорки** (Kafka, BACKUP на S3, кластерный блок) — см. таблицу ниже. Чтение озера Iceberg из ClickHouse описано в docs, отдельных SQL под `iceberg()` в этой папке нет.

---

## Глоссарий (термины при первом появлении)

| Термин | Что это |
|--------|---------|
| **ClickHouse** | Колоночная аналитическая БД: данные хранятся по столбцам, удобно считать SUM/COUNT по миллиардам строк. |
| **OLAP** | Аналитическая нагрузка (агрегации, отчёты), в отличие от OLTP (много мелких транзакций). |
| **MergeTree** | Базовый движок таблиц ClickHouse: данные пишутся кусками (**parts**), фоновые **merges** склеивают их. |
| **part** | Кусок данных на диске (один или несколько файлов колонок) внутри партиции. |
| **merge** | Фоновый процесс слияния parts; на merge срабатывают TTL, дедуп Replacing, коллапс Sign и т.д. |
| **PARTITION BY** | Как нарезать таблицу на партиции (часто по месяцу) — удобно дропать/отключать целый месяц. |
| **ORDER BY / sorting key** | Порядок сортировки внутри part; влияет на сжатие и скорость фильтров. Часто совпадает с primary key. |
| **TTL** (Time To Live) | Срок жизни строк/колонок: удаление, перенос на другой диск, recompress, rollup — обычно на merge. |
| **MV** (Materialized View) | Материализованное представление: при INSERT в исходную таблицу автоматически пишет в целевую (часто агрегат). |
| **AMT** (AggregatingMergeTree) | Движок для хранения **AggregateFunction**-состояний; финализация через `-Merge`. |
| **RMT** (ReplacingMergeTree) | Движок: при merge оставляет одну версию строки по ключу сортировки (часто с колонкой версии). |
| **CollapsingMergeTree** | Движок с колонкой `Sign` (±1): пары строк «отменяют» друг друга при merge. |
| **Projection** | projection (проекция — альтернативный ORDER BY или агрегат внутри MergeTree) |
| **Dictionary** | dictionary (словарь — справочник в памяти для быстрого `dictGet` без JOIN) |
| **Kafka Engine** | Движок-таблица, читающая топик Kafka/Redpanda; обычно + MV → MergeTree. |
| **Keeper** (ClickHouse Keeper) | Сервис координации (аналог ZooKeeper) для репликации и распределённых DDL. |
| **ReplicatedMergeTree** | MergeTree с репликацией через Keeper: несколько реплик одной таблицы. |
| **Distributed** | Движок-«прокси»: раздаёт запросы/вставки по шардам кластера. |
| **async_insert** | Режим: мелкие INSERT буферизуются на сервере и сбрасываются батчем. |
| **mutation** | mutation (мутация — тяжёлая перепись parts через `ALTER … UPDATE/DELETE`); есть lightweight DELETE. |
| **MinIO** | S3-совместимое объектное хранилище; в PolyLake — бакеты `warehouse` (корень озера — префикс таблиц Iceberg на object storage), `clickhouse-backups`, `raw`. |
| **Redpanda** | Брокер с протоколом Kafka; в Compose заменяет Kafka для локального стенда. |
| **Compose** (Docker Compose) | Описание и запуск нескольких контейнеров одной командой — primary local stack v1. |

Домены продукта (имена не переводим): **TransitPulse** (мобильность / поездки), **MarketPulse** (маркетплейс), **SensorGrid** (IoT-телеметрия).

---

## Структура

```
clickhouse/
├── README.md                 # этот файл
├── docker/                   # XML → монтируются в CH-контейнеры Compose
│   ├── config.d/             # Keeper endpoint, macros, remote_servers, storage
│   ├── users.d/              # default user, пустой пароль (только local)
│   ├── keeper/               # образец keeper_config.xml (фактический mount — compose/keeper/)
│   └── README.md
├── sql/                      # 01–27: DDL/DML-демо по темам интервью
└── benchmarks/               # B01–B03: сравнение паттернов + метрики
    └── README.md
```

| Путь | Зачем | Как пользоваться |
|------|--------|------------------|
| `docker/` | Конфиг серверов `clickhouse-01` / `clickhouse-02` | Правите XML → recreate контейнера; детали в [`docker/README.md`](docker/README.md) |
| `sql/` | Пошаговые демо MergeTree-семейства, TTL, MV, ops | `clickhouse-client` / HTTP `:8123` после bootstrap (первичный подъём — скрипт стартует Compose и зависимости) |
| `benchmarks/` | Сравнение MT vs RMT, MV vs Projection, TTL | Те же команды; смотрите `system.query_log` / `parts` |

Теория (статьи): [`docs/clickhouse/`](../docs/clickhouse/README.md). Карта репо: [`docs/PROJECT_MAP.md`](../docs/PROJECT_MAP.md).

---

## Как связан Compose

Файл [`compose/docker-compose.yml`](../compose/docker-compose.yml):

| Сервис | Контейнер | Порты на хосте | Связь с этой папкой |
|--------|-----------|----------------|---------------------|
| `clickhouse-01` | `polylake-ch-01` | HTTP **8123**, native **9002** | volume: `clickhouse/docker/config.d` → `/etc/clickhouse-server/config.d`, `users.d` → `…/users.d` |
| `clickhouse-02` | `polylake-ch-02` | 8124 / 9003 | Тот же mount; профиль Compose **`ha`** (по умолчанию не стартует) |
| `clickhouse-keeper-01` | `polylake-keeper-01` | **9181** | Конфиг из **`compose/keeper/keeper_config.xml`**, не из `clickhouse/docker/keeper/` |
| MinIO | `polylake-minio` | S3 **9000**, UI **9001** | Бакет `clickhouse-backups` (для BACKUP); native CH специально на **9002**, чтобы не конфликтовать с MinIO |
| Redpanda | — | Kafka **9092** | Для реального Kafka Engine в `12_*.sql` (блок закомментирован) |

Подъём:

```powershell
# из корня репо (bootstrap — первичный подъём стенда Compose)
.\scripts\bootstrap.ps1
# или
docker compose -f compose/docker-compose.yml up -d
```

Проверка: `curl http://127.0.0.1:8123/ping` → `Ok.`

Опциональная вторая реплика: `docker compose -f compose/docker-compose.yml --profile ha up -d`.

---

## Как запускать SQL

Compose должен быть поднят. Пользователь `default`, пароль пустой (local-only).

```powershell
# Рекомендуемый способ (внутри контейнера, native-порт 9000 внутри сети)
Get-Content clickhouse\sql\01_mergetree_basics.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery

# HTTP с хоста
curl.exe "http://localhost:8123/" --data-binary "@clickhouse/sql/01_mergetree_basics.sql"

# Native с хоста (порт 9002!)
clickhouse-client --host 127.0.0.1 --port 9002 --multiquery < clickhouse/sql/01_mergetree_basics.sql
```

Бенчмарки — так же из `clickhouse/benchmarks/` (см. [`benchmarks/README.md`](benchmarks/README.md)).

После правок XML в `docker/`:

```powershell
docker compose -f compose/docker-compose.yml up -d --force-recreate clickhouse-01
```

---

## `sql/` — полный плейлист (01–27)

Скрипты создают БД `demo` и/или `polylake`. Большинство **самодостаточны** (DROP + CREATE + INSERT + SELECT). Запускайте по одному файлу.

### Семейство MergeTree и ingest

| Файл | Тема | Домен | Runnable? |
|------|------|-------|-----------|
| `01_mergetree_basics.sql` | MergeTree, PARTITION/ORDER BY, `index_granularity` | TransitPulse (поездки) | ✅ |
| `02_replacing_mergetree.sql` | ReplacingMergeTree + `FINAL` / `argMax` | MarketPulse (заказы) | ✅ |
| `03_aggregating_mergetree_mv.sql` | AMT + State/Merge + incremental MV | SensorGrid | ✅ |
| `10_projections.sql` | Projections (альт. ORDER BY / агрегат) | TransitPulse | ✅ |
| `11_dictionaries.sql` | Dictionaries (SKU / category) | MarketPulse | ✅ |
| `12_kafka_pipeline.sql` | Паттерн Kafka → MV → MergeTree | TransitPulse | ✅ staging; блок `ENGINE=Kafka` закомментирован — раскомментировать при живом Redpanda |
| `14_collapsing_mergetree.sql` | CollapsingMergeTree (`Sign`) | TransitPulse (статус поездки) | ✅ |
| `15_summing_mergetree.sql` | SummingMergeTree + totalling MV | MarketPulse (клики) | ✅ |
| `16_versioned_collapsing.sql` | VersionedCollapsingMergeTree (Sign + Version) | TransitPulse (споры / CDC out-of-order) | ✅ |
| `17_graphite_mergetree.sql` | GraphiteMergeTree | SensorGrid | ⚠️ таблица создаётся; rollup-правила без `graphite_rollup` в config могут отличаться |

### TTL (все варианты)

| Файл | Тема | Домен | Runnable? |
|------|------|-------|-----------|
| `04_ttl_delete.sql` | TTL … DELETE | SensorGrid | ✅ |
| `05_ttl_where.sql` | TTL DELETE WHERE (разный retention по severity) | SensorGrid | ✅ |
| `06_ttl_group_by_set.sql` | TTL GROUP BY … SET (rollup перед удалением) | SensorGrid | ⚠️ зависит от версии CH |
| `07_ttl_to_disk_volume.sql` | TTL TO DISK / TO VOLUME | SensorGrid / tiered | ⚠️ полный hot/cold нужен `storage_policy`; в скрипте есть fallback-демо; policy `hot_cold` уже в `docker/config.d/storage.xml` |
| `08_ttl_recompress.sql` | TTL RECOMPRESS (LZ4 → ZSTD) | TransitPulse | ✅ |
| `09_ttl_column.sql` | Column-level TTL (обнуление тяжёлой колонки) | TransitPulse | ✅ |

### Типы, индексы, мутации, окна, вставки

| Файл | Тема | Домен | Runnable? |
|------|------|-------|-----------|
| `18_data_types_demo.sql` | UUID, Decimal, Map, Array, Enum, DateTime64… | все три | ✅ |
| `19_skipping_indexes.sql` | bloom / ngrambf / minmax | MarketPulse + TransitPulse | ✅ |
| `20_mutations_lightweight_delete.sql` | mutation vs lightweight DELETE vs RMT | MarketPulse / SensorGrid | ✅ |
| `21_window_explain.sql` | WINDOW + EXPLAIN | TransitPulse / SensorGrid | ✅ |
| `22_async_inserts.sql` | батч vs `async_insert` | SensorGrid | ✅ |

### Ops, кластер, безопасность, JOIN

| Файл | Тема | Домен | Runnable? |
|------|------|-------|-----------|
| `13_system_tables_playbook.sql` | `system.parts`, merges, query_log… | ops | ✅ |
| `23_backup_restore.sql` | BACKUP / RESTORE | MarketPulse | ⚠️ DDL/INSERT ок; BACKUP на Disk/S3 нужен настроенный disk — иначе блок упадёт |
| `24_distributed_and_replicated.sql` | local MergeTree + комментарии Distributed/RMT | TransitPulse | ✅ single-node; кластерный блок — при `--profile ha` + macros |
| `25_roles_quotas.sql` | роли, квоты, row policies | MarketPulse / BI | ✅ на `default` с `access_management=1` |
| `26_partitions_attach_detach.sql` | DETACH / ATTACH / DROP PARTITION | TransitPulse | ✅ |
| `27_joins_array_join.sql` | JOIN + ARRAY JOIN | SensorGrid / MarketPulse | ✅ |

Связь файл → статья: [`docs/clickhouse/README.md`](../docs/clickhouse/README.md).

---

## Почему так спроектировано (интервью / продукт)

1. **Сначала MergeTree-демо, потом lake reads.** На собесе спрашивают parts, ORDER BY, TTL, MV — это отрабатывается на локальных таблицах за секунды. Iceberg/`iceberg()` — отдельный **cold path** (холодный путь — чтение озера, не горячий ingest) ([`docs/clickhouse/iceberg-read.md`](../docs/clickhouse/iceberg-read.md), [`docs/iceberg/clickhouse-iceberg.md`](../docs/iceberg/clickhouse-iceberg.md)): нужен **catalog** (каталог метаданных таблиц) + файлы на MinIO, в v1 Compose catalog ещё не поднят.
2. **Нумерация = учебный порядок.** `01`–`03` ядро движков → `04`–`09` TTL → ускорения (`10`–`12`) → ops (`13`) → остальные движки и продвинутые темы (`14`–`27`).
3. **Домены в DDL.** Одни и те же абстракции объясняются на поездках / заказах / телеметрии — интервьюеры ценят продуктовый контекст.
4. **Конфиги отдельно от SQL.** XML в `docker/` показывают Keeper, macros, remote_servers, hot/cold — то, что на собесе «как поднять реплику», без смешивания с учебными INSERT.
5. **Бенчмарки короткие.** Не нагрузочный стенд, а «покажи на цифрах, чем FINAL дороже» и «MV vs Projection».

---

## Порядок изучения / прогона для интервью

Рекомендуемый маршрут (1–2 вечера + повторение):

1. Поднять стенд: `scripts/bootstrap.*` (bootstrap — первичный подъём) → ping `:8123`.
2. Прочитать [`docs/clickhouse/architecture.md`](../docs/clickhouse/architecture.md) + [`mergetree-family.md`](../docs/clickhouse/mergetree-family.md).
3. Прогнать **`01` → `02` → `03` → `14` → `15` → `16`** (семейство движков).
4. Весь блок TTL **`04`–`09`** + [`ttl-complete.md`](../docs/clickhouse/ttl-complete.md).
5. **`10` projections**, **`11` dictionaries**, **`12` kafka** (паттерн MV).
6. **`13` system tables** — playbook отладки.
7. **`18`–`22`**, **`26`–`27`**, **`20`**, **`25`** по чеклисту.
8. **`24`** + [`keeper-and-replication.md`](../docs/clickhouse/keeper-and-replication.md); опционально `--profile ha`.
9. Бенчмарки **B01–B03** и разбор метрик.
10. Холодный путь: docs Iceberg + идея `iceberg()` (без обязательного прогона lake SQL из ClickHouse).

Чеклист: [`docs/INTERVIEW_CHECKLIST.md`](../docs/INTERVIEW_CHECKLIST.md).

---

## Связь с доменами

| Домен | Типичные паттерны в ClickHouse | SQL |
|-------|--------------------------------|-----|
| **TransitPulse** | Kafka→MV→MT; Collapsing статусов; VersionedCollapsing споров; projections; column TTL geojson | `01`, `08`–`10`, `12`, `14`, `16`, `21`, `26` |
| **MarketPulse** | RMT заказов; dictionaries SKU; Summing кликов; skip indexes; ACL по seller | `02`, `11`, `15`, `19`, `20`, `23`, `25` |
| **SensorGrid** | AMT часовые агрегаты; все TTL; async_insert; arrays / ARRAY JOIN; Graphite | `03`–`07`, `17`, `22`, `27` |

Горячий путь (hot path) живёт здесь; история, **schema evolution** (эволюция схемы — безопасное изменение колонок в Iceberg) и **time travel** (путешествие во времени — чтение снимка озера по snapshot id) — в [`lakehouse/`](../lakehouse/README.md).

---

## `docker/` и `benchmarks/`

- Конфиги, recreate, порты, security: [`docker/README.md`](docker/README.md)
- Сценарии B01–B03 и метрики: [`benchmarks/README.md`](benchmarks/README.md)

---

## Документация

- Индекс тем CH: [`docs/clickhouse/README.md`](../docs/clickhouse/README.md)
- Iceberg-чтение из CH: [`docs/clickhouse/iceberg-read.md`](../docs/clickhouse/iceberg-read.md)
- Compose: [`compose/README.md`](../compose/README.md)
- Lakehouse: [`lakehouse/README.md`](../lakehouse/README.md)
- K8s (**scaffold** (каркас — заготовки манифестов) без полного prod **wiring** (обвязка — связка сервисов, конфигов и зависимостей)): [`k8s/README.md`](../k8s/README.md)
- Карта репо: [`docs/PROJECT_MAP.md`](../docs/PROJECT_MAP.md)
- Чеклист: [`docs/INTERVIEW_CHECKLIST.md`](../docs/INTERVIEW_CHECKLIST.md)
