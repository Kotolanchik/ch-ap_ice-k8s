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
| Iceberg теория | [`docs/iceberg/`](docs/iceberg/README.md) (после [iceberg-internals](docs/architecture/iceberg-internals.md)) | REST+Trino ✅; SQL `01`–`12` через Spark SQL e2e |
| Spark / Trino | [`docs/operations/spark-vs-trino.md`](docs/operations/spark-vs-trino.md) | `run-job.sh` → реальный Iceberg ETL; Trino SELECT |
| Kubernetes | [`docs/kubernetes/`](docs/kubernetes/README.md) (после [kubernetes-internals](docs/architecture/kubernetes-internals.md)) | kind + `kubectl apply` (cluster-coexist рядом с Compose) |
| Собеседование | [`docs/INTERVIEW_CHECKLIST.md`](docs/INTERVIEW_CHECKLIST.md) · HTML [`course/parts/practice/02-interview-matrix.html`](course/parts/practice/02-interview-matrix.html) | устные ответы + лабы из study-plan |
| HTML-учебник | [`course/index.html`](course/index.html) · [`course/README.md`](course/README.md) | Parts 0–VII (`python -m http.server 8765` из корня) |
| Эксплуатация | [`docs/operations/`](docs/operations/README.md) | day-to-day команды |

---

## HTML-учебник (PolyLake Expert Textbook)

Параллельная «книжная» подача тех же тем: аналогия → модель → лаба → собеседование. Стиль терминов — [`docs/STYLE_RU.md`](docs/STYLE_RU.md).

**Открытие (из корня репо, чтобы работали кнопки «Открыть файл»):**

Сначала останови любой старый `python -m http.server … --directory course`. Затем из **корня** репозитория (не из `course/`):

```bash
python -m http.server 8765
```

Браузер: **http://127.0.0.1:8765/course/**  
Не открывай только `http://127.0.0.1:8765/` как «курс» и не используй `--directory course` — иначе `/course/` и fetch к `/clickhouse/sql/…` дадут 404.

| Что | Путь |
|-----|------|
| Обложка / карта Parts | [`course/index.html`](course/index.html) |
| Самое главное | [`course/essentials.html`](course/essentials.html) |
| Глоссарий | [`course/glossary.html`](course/glossary.html) |
| Best practices | [`course/best-practices.html`](course/best-practices.html) |
| TTL → cold / CH | [`course/parts/ch/04-ttl-partitions.html`](course/parts/ch/04-ttl-partitions.html) |
| Data Vault 2.0 | [`course/parts/wiring/03-data-vault.html`](course/parts/wiring/03-data-vault.html) |
| Airflow | [`course/parts/wiring/04-airflow.html`](course/parts/wiring/04-airflow.html) |
| BI | [`course/parts/wiring/05-bi-dashboards.html`](course/parts/wiring/05-bi-dashboards.html) |
| Mart reload · snapshot switch | [`course/parts/wiring/06-mart-reload.html`](course/parts/wiring/06-mart-reload.html) |
| Interview + эталонные ответы | [`course/parts/practice/02-interview-matrix.html`](course/parts/practice/02-interview-matrix.html) |
| Как устроен курс | [`course/README.md`](course/README.md) |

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
| **Apache Spark** | ✅ `polylake-spark`; jobs `ingest`/`compact`/`expire` пишут/обслуживают Iceberg (REST + MinIO) |
| **Trino** | ✅ `:8080`; `SHOW CATALOGS`/`SCHEMAS`; CREATE/INSERT/SELECT; verify count после Spark |
| **MinIO image** | ✅ `pgsty/silo` (fork; `minio/minio` / `minio/mc` сняты с Docker Hub) |
| Второй узел ClickHouse | ✅ `--profile ha`; RMT; Distributed; failover smoke (stop ch-02 → ch-01 отвечает) |
| ClickHouse SQL `01`–`28` | ✅ `01`–`27` + `28_iceberg_read.sql` (см. [`RUN_LOG`](docs/operations/RUN_LOG.md)) |
| Iceberg SQL `01`–`12` | ✅ Spark SQL e2e (`run-spark-sql.sh` / `scripts/run-iceberg-sql.ps1`) + `00_seed` |
| ClickHouse `iceberg()` read | ✅ path-style `http://minio:9000/warehouse/...` + `minio_iceberg.xml`; MoR deletes на trips — ограничение CH 24.8 |
| kind-кластер | ✅ `winget` → kind 0.33; `cluster-coexist.yaml` рядом с Compose; apply namespace/rbac/cm/netpol |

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
| Spark jobs | [`lakehouse/spark/jobs/`](lakehouse/spark/jobs/README.md) |
| Trino props | [`lakehouse/trino/`](lakehouse/trino/README.md) |

### Сделай руками

- [ ] Прочитать [`docs/architecture/iceberg-internals.md`](docs/architecture/iceberg-internals.md), затем [`docs/iceberg/overview.md`](docs/iceberg/overview.md) + [`architecture.md`](docs/iceberg/architecture.md)
- [ ] Проверить REST: `curl.exe http://127.0.0.1:8181/v1/config`
- [ ] Trino: `docker exec polylake-trino trino --execute "SHOW SCHEMAS FROM iceberg"`
- [ ] Скопировать `lakehouse/catalogs/rest-catalog.env.example` → `WAREHOUSE=s3://warehouse/` (`rest-catalog.env` не коммитить)
- [ ] Spark SQL: `.\scripts\run-iceberg-sql.ps1` или `run-spark-sql.sh` для `01`–`12`
- [ ] Job: `docker exec polylake-spark bash /opt/polylake/spark/bin/run-job.sh /opt/polylake/spark/jobs/ingest_transitpulse.py`
- [ ] Связать с CH: [`docs/clickhouse/iceberg-read.md`](docs/clickhouse/iceberg-read.md) + `clickhouse/sql/28_iceberg_read.sql`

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

- [ ] `winget install Kubernetes.kind` (если нет в PATH)
- [ ] Рядом с Compose: `kind create cluster --config k8s/kind/cluster-coexist.yaml` (без hostPort-конфликта)
- [ ] Без Compose на :9000/:8123: можно `cluster.yaml` с port mappings
- [ ] `kubectl apply -f k8s/manifests/namespace.yaml` + rbac / configmap / networkpolicy
- [ ] Тяжёлые Deployment MinIO/CH — **не** параллельно с Compose на тех же host-портах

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

1. **REST Catalog / Trino / Spark Iceberg** — ✅ Compose; SQL `01`–`13` e2e; jobs пишут в warehouse; не production-hardening (JdbcCatalog in-memory у sample REST).
2. **ClickHouse `iceberg()`** — ✅ path-style MinIO; MoR deletes — **лимит CH 24.8**, workaround: `13_mor_rewrite_for_ch.sql` (rewrite + CTAS) → count trips=7.
3. **kind** — ✅ coexist рядом с Compose (без port war); full Deploy стека в kind — только после `compose down` + `cluster.yaml`.
4. **CH multi-node** — ✅ RMT+Distributed+Keeper + failover; ✅ multi-shard (`polylake_ms`) + quorum insert (`29_*.sql`); ❌ network partition не моделировали.
5. **ON CLUSTER в `24_*.sql`** — ✅ раскомментирован и прогнан (tp_trips_rmt/dist, replicas=2/2).
6. **Образы MinIO** — `pgsty/silo` (официальные `minio/*` сняты с Docker Hub).
7. **Облако (Yandex Cloud и т.п.)** — отложено; политика local-first.
8. **HTML-курс** — [`course/index.html`](course/index.html) (учебник PolyLake).

Факт-лог: [`docs/operations/RUN_LOG.md`](docs/operations/RUN_LOG.md).

---

## Куда идти после «сегодня»

1. Закрыть фазу 00–01 в [`docs/study-plan/TRACK.md`](docs/study-plan/TRACK.md).
2. Пройти SQL `04`–`11`, `18`–`22`, `26`–`27` по фазам 02–03.
3. Фаза 04: Kafka (`12`), system tables (`13`), backup (`23`), roles (`25`) — с оговорками из RUN_LOG.
4. Iceberg SQL e2e + Spark jobs + CH `28_iceberg_read.sql`.
5. kind coexist + манифесты; полный K8s Deploy — отдельно от Compose.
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
