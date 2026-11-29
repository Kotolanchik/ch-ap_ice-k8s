# PROJECT_MAP — что / где / зачем / как

Карта репозитория **PolyLake** (учебная платформа lakehouse (озёрный склад — таблицы на object storage + каталог): озеро данных + OLAP). Каждый крупный путь описан по схеме **что → зачем → как запускать**.

---

## Корень репозитория

| Путь | Что | Зачем | Как |
|------|-----|-------|-----|
| [`README.md`](../README.md) | Обзор проекта, стек, быстрый старт | Точка входа для людей и рекрутеров | Читать → `scripts/bootstrap.*` (bootstrap — первичная инициализация) |
| `requirements.txt` | Зависимости Python-генераторов | Единый список пакетов без Poetry в v1 | `pip install -r requirements.txt` |
| `.gitignore` | Игнор `.env`, venv, дампов, kubeconfig kind | Не коммитить секреты и артефакты | Автоматически |

---

## `compose/` — локальная инфраструктура (Docker Compose)

| Путь | Что | Зачем | Как |
|------|-----|-------|-----|
| `compose/docker-compose.yml` | MinIO, Redpanda, ClickHouse (+ Keeper); profile `analytics` → Airflow + Metabase | Локальный стенд без Kubernetes (K8s — оркестратор контейнеров) | `docker compose -f compose/docker-compose.yml up -d` (+ `--profile analytics`) |
| `compose/.env.example` | Шаблон переменных окружения | Документировать порты и пароли | Скопировать в `.env` |
| [`compose/README.md`](../compose/README.md) | Запуск, порты, тома (volumes) | Операционная шпаргалка | Следовать чеклисту |
| [`airflow/`](../airflow/README.md) | DAG-и учебные (TTL cold, Iceberg→marts, reload) | Оркестрация lab-сценариев | `--profile analytics`; UI `:8088` |
| [`bi/`](../bi/README.md) | Metabase + ClickHouse driver | BI над `marts.*` | UI `:3000` |

**Бакеты MinIO (S3-совместимое объектное хранилище):** `warehouse`, `clickhouse-backups`, `raw`  
**Порты (см. compose README):** MinIO API `9000`, консоль `9001`, Redpanda Kafka `9092`, админ `9644`, ClickHouse HTTP `8123`/`8124`, native `9002`/`9003`; Airflow `8088`, Metabase `3000`.

---

## `clickhouse/` — ClickHouse (колоночная СУБД для OLAP)

| Путь | Что | Зачем | Как |
|------|-----|-------|-----|
| [`clickhouse/README.md`](../clickhouse/README.md) | Исчерпывающий индекс CH | Структура, Compose, плейлист 01–27, порядок интервью | Читать |
| `clickhouse/docker/` | XML config.d / users.d | Keeper endpoint, macros, remote_servers, hot/cold | Монтируется в Compose; [`docker/README.md`](../clickhouse/docker/README.md) |
| **`clickhouse/sql/`** | SQL-демо (`01`–`30`) + `datavault/` + `marts/` | MergeTree*, TTL→cold, DV2, Kafka, ops, JOIN… | `docker exec -i polylake-ch-01 clickhouse-client --multiquery` |
| `clickhouse/benchmarks/` | B01–B03 | MT vs RMT, MV vs Projection, TTL | HTTP `:8123` / native `:9002` |
| [`docs/clickhouse/`](clickhouse/README.md) | Тематические статьи по CH | Теория + связь с доменами | См. [`docs/clickhouse/README.md`](clickhouse/README.md) |

---

## `lakehouse/` — Apache Iceberg (открытый табличный формат озера данных)

| Путь | Что | Зачем | Как |
|------|-----|-------|-----|
| [`lakehouse/README.md`](../lakehouse/README.md) | Исчерпывающий обзор озера | MinIO→Iceberg→Spark/Trino/CH; stub (заглушка) vs runnable | Читать |
| `lakehouse/sql/iceberg/` | DDL и демо SQL (`01`–`12`) | Домены, evolution, CoW/MoR, maintenance (обслуживание — регулярные работы по компактации и очистке), metadata | Spark SQL / Trino при живом REST catalog |
| `lakehouse/spark/jobs/` | stub (заглушка) jobs: ingest, compact, expire | TransitPulse / SensorGrid | `python …` → stub exit; кластера Spark в v1 нет |
| `lakehouse/trino/` | `catalog/iceberg.properties` | Конфиг коннектора Trino | Смонтировать в Trino; сервиса в Compose нет |
| `lakehouse/catalogs/` | `rest-catalog.env.example` | ENV REST + MinIO | Копировать в `rest-catalog.env` (не коммитить) |
| [`docs/iceberg/`](iceberg/README.md) | Полный курс Iceberg в репо | Подготовка к собеседованию | См. [`docs/iceberg/README.md`](iceberg/README.md) |

---

## `k8s/` — Kubernetes (манифесты и Helm)

| Путь | Что | Зачем | Как |
|------|-----|-------|-----|
| [`k8s/README.md`](../k8s/README.md) | Обзор K8s-части | Деплой платформы в кластер | Читать |
| `k8s/kind/` | Конфиг кластера kind (Kubernetes in Docker) | Локальный K8s на ноутбуке | См. `k8s/kind/README.md` |
| `k8s/manifests/` | Платформа + **Ingress** (входной HTTP(S)-трафик), **HPA** (Horizontal Pod Autoscaler — автомасштаб по нагрузке), **StatefulSet**, NetPol, **RBAC** (ролевой доступ), **CronJob**, monitoring stub (заглушка) | Учебный набор для kind | `kubectl apply -f k8s/manifests/` (не мешать SS и Deployment CH) |
| `k8s/helm/polylake/` | Helm **chart** (чарт — пакет шаблонов) | Упаковка платформы | `helm install` (каркас + ingress/hpa/cronjob) |
| [`docs/kubernetes/`](kubernetes/README.md) | 19 тем по K8s | Инженерка / собеседование | См. [`docs/kubernetes/README.md`](kubernetes/README.md) |

---

## `data/` — данные для демо

| Путь | Что | Зачем | Как |
|------|-----|-------|-----|
| `data/generators/` | Python-генераторы событий | Синтетика для трёх доменов | `python data/generators/run_all.py` |
| `data/seeds/` | Небольшие JSON/CSV (10–50 строк) | Офлайн-демо без генератора | Копировать / INSERT |
| `data/out/` | Выход генераторов (в `.gitignore`) | Локальные прогоны | Не коммитить |

**Домены (имена продуктов):** **TransitPulse** (мобильность), **MarketPulse** (маркетплейс), **SensorGrid** (IoT-телеметрия).

---

## `docs/` — документация

| Путь | Что | Зачем | Как |
|------|-----|-------|-----|
| `PROJECT_MAP.md` | Этот файл | Навигация по репо | Читать |
| [`INTERVIEW_CHECKLIST.md`](INTERVIEW_CHECKLIST.md) | Чеклист CH / Iceberg / K8s со статусами | Подготовка к интервью | Отмечать ✅🟡❌ |
| **[`study-plan/`](study-plan/README.md)** | Учебный план фаз `00`–`09` + [`TRACK.md`](study-plan/TRACK.md) | Порядок изучения с лабами и ссылками на реальные пути | Начать с [`study-plan/00-orientation.md`](study-plan/00-orientation.md) |
| **[`operations/`](operations/README.md)** | Практический гайд: bootstrap (первичная инициализация), CH, MinIO, Redpanda, Spark/Trino stub (заглушка), kind | Как пользоваться стендом day-to-day | [`operations/README.md`](operations/README.md) → [`day-to-day.md`](operations/day-to-day.md), [`spark-vs-trino.md`](operations/spark-vs-trino.md) |
| `domains/` | Описание трёх доменов | Продуктовый контекст | [`domains/README.md`](domains/README.md) |
| `architecture/` | E2E-обзор + **mental models** CH / Iceberg / K8s | Сначала картина платформы, потом internals для интервью | [`overview.md`](architecture/overview.md) → [`clickhouse-internals.md`](architecture/clickhouse-internals.md) · [`iceberg-internals.md`](architecture/iceberg-internals.md) · [`kubernetes-internals.md`](architecture/kubernetes-internals.md); также [`data-flow.md`](architecture/data-flow.md), [`local-vs-cloud.md`](architecture/local-vs-cloud.md) |
| **`clickhouse/`** | Статьи по ClickHouse | Глубина по OLAP | [`clickhouse/README.md`](clickhouse/README.md) |
| **`iceberg/`** | Статьи по Iceberg | Глубина по lakehouse (озёрный слой) | [`iceberg/README.md`](iceberg/README.md) |
| **`kubernetes/`** | Статьи по Kubernetes | Деплой и эксплуатация | [`kubernetes/README.md`](kubernetes/README.md) |

---

## `scripts/` — автоматизация

| Путь | Что | Зачем | Как |
|------|-----|-------|-----|
| `bootstrap.ps1` / `.sh` | Каталоги + Compose + ожидание + бакеты/топики | Инфраструктура «одной командой» (bootstrap) | Из корня репо |
| `smoke.ps1` / `.sh` | Health-check: MinIO, Redpanda, `SELECT` в CH | smoke (дымовая проверка) после bootstrap | После bootstrap |
| `demo-snapshot-reload.ps1` / `.sh` | Snapshot A(bad)→B(good) → reload marts → Metabase URL | E2E time travel / mart reload | После CH (+ опц. Spark/analytics) |
| `generate-data.ps1` / `.sh` | Обёртка над `run_all.py` | Единый UX Windows/Linux | `-Count`, `-Domain` |

---

## `.github/workflows/`

| Путь | Что | Зачем | Как |
|------|-----|-------|-----|
| `smoke.yml` | CI: `py_compile` генераторов, проверка compose config | Дымовая проверка CI без полного стека | GitHub Actions на push/PR |

---

## Соглашения

1. **UTF-8** везде.
2. Секреты только в `.env` (не в git).
3. Генераторы пишут в `data/out/`; seed (начальное наполнение) — в git (`data/seeds/`).
4. Порты и имена сервисов — источник истины в `compose/docker-compose.yml`.
5. Документация — понятный русский; при первом упоминании термина — расшифровка (см. `.cursor/rules/russian-docs-terminology.mdc`).

---

## Отложено (вне v1)

| Путь | Что | Зачем |
|------|-----|-------|
| `terraform/` и облачные провайдеры | Облачный деплой | Phase 5; **Yandex Cloud в v1 не используем** — см. [`architecture/local-vs-cloud.md`](architecture/local-vs-cloud.md) |