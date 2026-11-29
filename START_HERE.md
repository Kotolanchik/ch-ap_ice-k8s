# START HERE — точка входа в PolyLake

Если вы открыли репозиторий и не знаете, **что читать**, **что запускать** и **что набрать руками** — начните с этого файла. Остальное (`README.md`, study-plan, operations) — детали; здесь — маршрут на первый день.

---

## Что такое PolyLake

**PolyLake** — это **имя учебной платформы этого репозитория**, а не отдельный скачиваемый продукт и не бренд ClickHouse / Iceberg.

- **Poly** = несколько доменов на одном стеке: **TransitPulse** (мобильность / поездки), **MarketPulse** (маркетплейс), **SensorGrid** (IoT-телеметрия).
- **Lake** = data lake / **lakehouse** (озёрный склад — таблицы на object storage + каталог метаданных): холодное озеро данных + аналитика рядом.

Это **зонтичное имя** локального стенда. Отдельного «приложения PolyLake» нет — вы не открываете его как сайт или desktop-app. Смотрите его в идентификаторах проекта:

| Где встречается | Что это |
|-----------------|---------|
| Docker Compose: контейнеры `polylake-…` | Префикс имён контейнеров / проекта Compose |
| Kubernetes: namespace `polylake` | Пространство имён K8s для ресурсов стенда |
| Helm: [`k8s/helm/polylake/`](k8s/helm/polylake/) | chart (Helm-чарт — пакет шаблонов) платформы |
| Документация и заголовки README | Брендинг / название учебного репо |

Практический смысл: подняли Compose → работаете с сервисами (`polylake-ch-01`, MinIO, Redpanda и т.д.); слово «PolyLake» просто объединяет весь этот стек.

---

## Что это за проект (один абзац)

**PolyLake** — учебная локальная **lakehouse**: холодное озеро на **Apache Iceberg** (открытый табличный формат с версионируемыми снимками) поверх **MinIO** (S3-совместимое объектное хранилище) + горячий **OLAP** (Online Analytical Processing — быстрые агрегации) в **ClickHouse** (колоночная СУБД) + потоки через **Redpanda** (брокер с протоколом Kafka) + учебный трек **Kubernetes (K8s)** — оркестратор контейнеров) через **kind** (Kubernetes IN Docker) и манифесты в `k8s/`. Три домена (см. выше). Цель репо — пройти темы собеседования **руками** на живом Compose-стенде, а не только читать теорию.

---

## Рекомендуемый путь новичка на сегодня (2–3 часа)

Делайте **по порядку**. Не прыгайте сразу в Iceberg REST или kind.

| Шаг | Время | Действие | Авто / руками |
|-----|-------|----------|---------------|
| 1 | 5 мин | Прочитать этот файл до конца раздела «Авто vs руками» | читать |
| 2 | 10 мин | `python -m pip install -r requirements.txt` | **вы печатаете** |
| 3 | 10–20 мин | `.\scripts\bootstrap.ps1` — Compose up, бакеты MinIO, топики Redpanda | **одна команда** (внутри — авто) |
| 4 | 5 мин | `.\scripts\smoke.ps1` — health MinIO / Redpanda / ClickHouse | **одна команда** |
| 5 | 5 мин | `docker exec polylake-ch-01 clickhouse-client -q "SELECT version()"` | **вы печатаете** |
| 6 | 20–40 мин | Прогнать SQL `01` → `02` → `03` (см. чеклист ClickHouse ниже) | **вы печатаете** pipeline |
| 7 | 20–40 мин | **Сначала архитектура:** [`docs/architecture/overview.md`](docs/architecture/overview.md) → праймеры [CH](docs/architecture/clickhouse-internals.md) / [Iceberg](docs/architecture/iceberg-internals.md) / [K8s](docs/architecture/kubernetes-internals.md); затем [`docs/domains/README.md`](docs/domains/README.md) | читать |
| 8 | 15 мин | Открыть [`docs/study-plan/TRACK.md`](docs/study-plan/TRACK.md) и отметить день 1 | читать / галочки |
| 9 | опц. | `.\scripts\generate-data.ps1 -Count 100` — синтетика в `data/out/` | **вы печатаете** |

**Exit сегодня:** стек зелёный по smoke, три SQL-демо выполнены, вы знаете порты `8123` / `9000` / `9001` / `9092`.

Дальше по дням — линейный трек: [`docs/study-plan/TRACK.md`](docs/study-plan/TRACK.md). Повседневные команды: [`docs/operations/day-to-day.md`](docs/operations/day-to-day.md).

---

## Карта: читать vs делать руками

| Цель | Читать | Делать руками |
|------|--------|---------------|
| Понять «зачем репо» | этот файл, [`README.md`](README.md), [`docs/PROJECT_MAP.md`](docs/PROJECT_MAP.md) | — |
| **Сначала архитектура** (mental models) | [`docs/architecture/overview.md`](docs/architecture/overview.md) + [CH](docs/architecture/clickhouse-internals.md) · [Iceberg](docs/architecture/iceberg-internals.md) · [K8s](docs/architecture/kubernetes-internals.md) | — |
| Поднять стенд | [`compose/README.md`](compose/README.md) | `bootstrap.ps1` + `smoke.ps1` |
| ClickHouse вглубь | [`docs/clickhouse/`](docs/clickhouse/README.md) (после [clickhouse-internals](docs/architecture/clickhouse-internals.md)) | `clickhouse/sql/01`–`27` через `docker exec` |
| Iceberg теория | [`docs/iceberg/`](docs/iceberg/README.md) (после [iceberg-internals](docs/architecture/iceberg-internals.md)) | REST+Trino ✅; SQL `01`–`12` — Spark-диалект (не полный e2e); stubs Spark |
| Spark / Trino | [`docs/operations/spark-vs-trino.md`](docs/operations/spark-vs-trino.md) | `python lakehouse/spark/jobs/*.py` → **stub** (заглушка) |
| Kubernetes | [`docs/kubernetes/`](docs/kubernetes/README.md) (после [kubernetes-internals](docs/architecture/kubernetes-internals.md)) | kind + `kubectl apply` (если kind установлен) |
| Собеседование | [`docs/INTERVIEW_CHECKLIST.md`](docs/INTERVIEW_CHECKLIST.md) | устные ответы + лабы из study-plan |
| Эксплуатация | [`docs/operations/`](docs/operations/README.md) | day-to-day команды |

---

## Авто vs «вы должны набрать»

### Делает скрипт / Compose за вас

После `.\scripts\bootstrap.ps1`:

- копирует `compose/.env.example` → `compose/.env` (если нет);
- `docker compose up -d` — MinIO, Redpanda, ClickHouse Keeper, ClickHouse-01;
- ждёт health;
- создаёт бакеты MinIO (`warehouse`, `clickhouse-backups`, `raw`);
- создаёт Kafka-топики Redpanda.

`.\scripts\smoke.ps1` только **проверяет** HTTP/Kafka/SQL — ничего не поднимает.

Готовые маленькие датасеты уже лежат в `data/seeds/` — демо ClickHouse часто **не требует** генераторов.

### Вы набираете сами (обязательно)

1. `pip install -r requirements.txt` (один раз).
2. `bootstrap` / `smoke` / `generate-data` — из корня репо.
3. Каждый SQL-файл:  
   `Get-Content clickhouse\sql\01_mergetree_basics.sql -Raw | docker exec -i polylake-ch-01 clickhouse-client --multiquery`
4. Интерактивный клиент: `docker exec -it polylake-ch-01 clickhouse-client`
5. Открыть MinIO Console в браузере: http://127.0.0.1:9001 (`minioadmin` / `minioadmin`)
6. Читать docs и отмечать TRACK / INTERVIEW_CHECKLIST.
7. (Опционально) kind, `kubectl`, Helm — **отдельный** трек; не часть «compose up».

### Что поднимает Compose сейчас (проверено на стенде)

| Компонент | Статус |
|-----------|--------|
| **Iceberg REST Catalog** (HTTP-каталог таблиц) | ✅ `polylake-iceberg-rest` (`tabulario/iceberg-rest:1.6.0`) → `:8181`, warehouse `s3://warehouse/` |
| **Apache Spark** | ⚪ `polylake-spark` keep-alive; Python jobs — **stub** (заглушка) exit 0, без реального Iceberg ETL |
| **Trino** | ✅ `:8080`; `SHOW CATALOGS`/`SCHEMAS`; CREATE/INSERT/SELECT Iceberg-таблиц через REST — проверено |
| **MinIO image** | ✅ `pgsty/silo` (fork; `minio/minio` / `minio/mc` сняты с Docker Hub) |
| Второй узел ClickHouse | ✅ `--profile ha`; RMT insert ch-01 → count ch-02; Distributed; `system.replicas` 2/2 |
| ClickHouse SQL `01`–`27` | ✅ все 27 exit 0 на `polylake-ch-01` (см. [`RUN_LOG`](docs/operations/RUN_LOG.md)); spot `01`–`04`,`13` на ch-02 |
| Iceberg SQL `01`–`12` | ⚪ файлы Spark-диалекта; **не** полный e2e; Trino CRUD — упрощённый, не эти файлы |
| ClickHouse `iceberg()` read | ❌ wiring S3/URI ещё падает (`BAD_ARGUMENTS`) |
| kind-кластер | ⏭ бинаря `kind` нет в PATH; `winget install Kubernetes.kind` затем create |

Базовый `up`: MinIO, Redpanda, Keeper, CH-01, REST, Trino, Spark.  
HA: `docker compose -f compose/docker-compose.yml --env-file compose/.env --profile ha up -d`  
Подробности: [`docs/operations/README.md`](docs/operations/README.md), лог: [`docs/operations/RUN_LOG.md`](docs/operations/RUN_LOG.md).

---

## Порты и имена контейнеров (шпаргалка)

| Сервис | Контейнер | Host-порт |
|--------|-----------|-----------|
| MinIO S3 | `polylake-minio` | **9000** |
| MinIO Console | то же | **9001** |
| Redpanda Kafka | `polylake-redpanda` | **9092** |
| ClickHouse HTTP | `polylake-ch-01` | **8123** |
| ClickHouse native (хост) | `polylake-ch-01` | **9002** (внутри контейнера :9000) |
| ClickHouse-02 HTTP (profile `ha`) | `polylake-ch-02` | **8124** |
| Keeper | `polylake-keeper-01` | **9181** |
| Iceberg REST Catalog | `polylake-iceberg-rest` | **8181** |
| Trino | `polylake-trino` | **8080** |
| Spark (keep-alive) | `polylake-spark` | **4040** / **7077** |

Native на хосте сдвинут на **9002**, чтобы не конфликтовать с MinIO **:9000**.

---

## ClickHouse

**Приоритет №1** в репо: глубина CH ≫ Iceberg ≫ K8s.

| Что | Ссылка |
|-----|--------|
| **Сначала:** mental model | [`docs/architecture/clickhouse-internals.md`](docs/architecture/clickhouse-internals.md) |
| Теория | [`docs/clickhouse/README.md`](docs/clickhouse/README.md) |
| SQL-демо | [`clickhouse/sql/`](clickhouse/sql/) (`01`–`27`) |
| Конфиги Compose | [`clickhouse/docker/`](clickhouse/docker/README.md) |
| Ops-команды | [`docs/operations/day-to-day.md`](docs/operations/day-to-day.md) § ClickHouse |

### Сделай руками (чеклист)

- [ ] `SELECT version()` через `docker exec`
- [ ] Прогнать `01_mergetree_basics.sql`
- [ ] Прогнать `02_replacing_mergetree.sql`
- [ ] Прогнать `03_aggregating_mergetree_mv.sql`
- [ ] Один TTL: `04` или `05`
- [ ] Позже по TRACK: `10` (projections), `11` (dictionaries), `19`, `20`, `21`, `22`, `27`
- [ ] Осторожно / могут упасть без подготовки: `12` (Kafka topics/engine), `23` (BACKUP privileges / S3), `07` (TTL TO DISK — multi-disk), `24` (нужен cluster / 2-й узел)

Шаблон запуска одного файла:

```powershell
Get-Content clickhouse\sql\01_mergetree_basics.sql -Raw |
  docker exec -i polylake-ch-01 clickhouse-client --multiquery
```

Журнал прогонов агента/стенда: [`docs/operations/RUN_LOG.md`](docs/operations/RUN_LOG.md) (появляется после полного прогона).

---

## Iceberg (озеро)

| Что | Ссылка |
|-----|--------|
| **Сначала:** mental model | [`docs/architecture/iceberg-internals.md`](docs/architecture/iceberg-internals.md) |
| Теория | [`docs/iceberg/README.md`](docs/iceberg/README.md) |
| SQL 01–12 | [`lakehouse/sql/iceberg/`](lakehouse/sql/iceberg/README.md) |
| Catalog ENV | [`lakehouse/catalogs/`](lakehouse/catalogs/README.md) |
| Spark stubs | [`lakehouse/spark/jobs/`](lakehouse/spark/jobs/README.md) |
| Trino props | [`lakehouse/trino/`](lakehouse/trino/README.md) |

### Сделай руками

- [ ] Прочитать [`docs/architecture/iceberg-internals.md`](docs/architecture/iceberg-internals.md), затем [`docs/iceberg/overview.md`](docs/iceberg/overview.md) + [`architecture.md`](docs/iceberg/architecture.md)
- [ ] Проверить REST: `curl.exe http://127.0.0.1:8181/v1/config`
- [ ] Trino: `docker exec polylake-trino trino --execute "SHOW SCHEMAS FROM iceberg"`
- [ ] Скопировать `lakehouse/catalogs/rest-catalog.env.example` → `WAREHOUSE=s3://warehouse/` (`rest-catalog.env` не коммитить)
- [ ] Запустить stub job: `python lakehouse/spark/jobs/ingest_transitpulse.py` — каркас без полного Iceberg submit
- [ ] Связать с CH: [`docs/clickhouse/iceberg-read.md`](docs/clickhouse/iceberg-read.md) (нужен заполненный warehouse)

Обычный `compose up` / bootstrap поднимает REST + Trino + Spark-контейнер; для 2-й ноды CH — `--profile ha`.

---

## Kubernetes

| Что | Ссылка |
|-----|--------|
| **Сначала:** mental model (с нуля) | [`docs/architecture/kubernetes-internals.md`](docs/architecture/kubernetes-internals.md) |
| Теория | [`docs/kubernetes/README.md`](docs/kubernetes/README.md) |
| kind | [`k8s/kind/README.md`](k8s/kind/README.md), [`docs/kubernetes/kind-local.md`](docs/kubernetes/kind-local.md) |
| Manifests | [`k8s/manifests/README.md`](k8s/manifests/README.md) |
| Helm chart | [`k8s/helm/polylake/`](k8s/helm/polylake/README.md) |

### Сделай руками (если kind установлен)

- [ ] `kind create cluster --config k8s/kind/cluster.yaml`
- [ ] `kubectl apply -f k8s/manifests/namespace.yaml` — безопасно
- [ ] Дальше: MinIO / Redpanda manifests — **не** параллельно с Compose на тех же host-портах без нужды
- [ ] StatefulSet ClickHouse vs Deployment — читать README манифестов, не apply «всё подряд» в конфликт с Compose

Если `kind` не найден в PATH (Windows): `winget install Kubernetes.kind` затем переоткройте терминал; пока — Compose + теория K8s из docs.

---

## Domains (предметные области)

| Домен | Суть | Док |
|-------|------|-----|
| **TransitPulse** | поездки, ТС, остановки | [`docs/domains/transitpulse.md`](docs/domains/transitpulse.md) |
| **MarketPulse** | заказы, SKU, цены, словари | [`docs/domains/marketpulse.md`](docs/domains/marketpulse.md) |
| **SensorGrid** | устройства, телеметрия, TTL hot/cold | [`docs/domains/sensorgrid.md`](docs/domains/sensorgrid.md) |

Обзор: [`docs/domains/README.md`](docs/domains/README.md). Seeds: [`data/seeds/README.md`](data/seeds/README.md). Генераторы: [`data/generators/README.md`](data/generators/README.md).

### Сделай руками

- [ ] Прочитать три domain-дока (обзорно, 15–20 мин)
- [ ] Открыть 1–2 seed-файла в `data/seeds/`
- [ ] Опционально: `.\scripts\generate-data.ps1 -Count 100` и заглянуть в `data/out/`

---

## Operations (повседневная работа со стендом)

| Файл | Зачем |
|------|--------|
| [`docs/operations/README.md`](docs/operations/README.md) | Что живо / что stub; cheat sheet |
| [`docs/operations/day-to-day.md`](docs/operations/day-to-day.md) | Команды день за днём |
| [`docs/operations/spark-vs-trino.md`](docs/operations/spark-vs-trino.md) | Роли writer vs interactive SQL |
| [`docs/operations/RUN_LOG.md`](docs/operations/RUN_LOG.md) | Фактический лог прогонов (smoke, SQL, kind) |

Study-plan (порядок обучения): [`docs/study-plan/README.md`](docs/study-plan/README.md) → **[`TRACK.md`](docs/study-plan/TRACK.md)**.

---

## Честный список stubs / пробелов

1. **REST Catalog / Trino** — ✅ в Compose; Trino CRUD Iceberg проверен; не production-hardening (JdbcCatalog in-memory у sample REST).
2. **Python Spark jobs** в `lakehouse/spark/jobs/*.py` — **stub** (заглушка: план + exit 0); контейнер Spark — keep-alive для ручного `spark-sql` / submit.
3. **Iceberg SQL 01–12** — Spark SQL диалект; **не** прогнаны e2e как файлы (Trino упрощённый CRUD ≠ эти скрипты).
4. **ClickHouse `iceberg()` read** — ❌ на стенде падает (`Bucket or key name are invalid in S3 URI`); wiring не закрыт.
5. **kind / полный K8s e2e** — ⏭ манифесты apply-ready; бинаря `kind` нет — только docs + install notes.
6. **CH multi-node** — ✅ RMT+Distributed+Keeper smoke есть; ❌ нет failover/kill-node/multi-shard в логе.
7. **Образы MinIO** — `pgsty/silo` (официальные `minio/*` сняты с Docker Hub).
8. **Облако (Yandex Cloud и т.п.)** — отложено; политика local-first.

Факт-лог: [`docs/operations/RUN_LOG.md`](docs/operations/RUN_LOG.md). Compose (CH HA + REST + Trino) закрывает основной interview-track по ClickHouse; озеро — частично.

---

## Куда идти после «сегодня»

1. Закрыть фазу 00–01 в [`docs/study-plan/TRACK.md`](docs/study-plan/TRACK.md).
2. Пройти SQL `04`–`11`, `18`–`22`, `26`–`27` по фазам 02–03.
3. Фаза 04: Kafka (`12`), system tables (`13`), backup (`23`), roles (`25`) — с оговорками из RUN_LOG.
4. Iceberg docs + SQL «на бумаге», stubs Spark.
5. K8s docs; kind — когда бинарь появится.
6. Чеклист уверенности: [`docs/INTERVIEW_CHECKLIST.md`](docs/INTERVIEW_CHECKLIST.md).

---

## Быстрые ссылки

| Нужно | Открыть |
|-------|---------|
| Этот вход | `START_HERE.md` (вы здесь) |
| Короткий README | [`README.md`](README.md) |
| Карта папок | [`docs/PROJECT_MAP.md`](docs/PROJECT_MAP.md) |
| Архитектура (mental models) | [`docs/architecture/overview.md`](docs/architecture/overview.md) · [CH](docs/architecture/clickhouse-internals.md) · [Iceberg](docs/architecture/iceberg-internals.md) · [K8s](docs/architecture/kubernetes-internals.md) |
| Учебный трек | [`docs/study-plan/TRACK.md`](docs/study-plan/TRACK.md) |
| Ops | [`docs/operations/day-to-day.md`](docs/operations/day-to-day.md) |
| GitHub | https://github.com/Kotolanchik/ch-ap_ice-k8s |
