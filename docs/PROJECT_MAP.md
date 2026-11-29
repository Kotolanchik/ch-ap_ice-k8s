# PROJECT_MAP — что / где / зачем / как

Карта репозитория **PolyLake** (учебная lakehouse-платформа: озеро данных + OLAP). Каждый крупный путь описан по схеме **что → зачем → как запускать**.

---

## Корень репозитория

| Путь | Что | Зачем | Как |
|------|-----|-------|-----|
| [`README.md`](../README.md) | Обзор проекта, стек, быстрый старт | Точка входа для людей и рекрутеров | Читать → `scripts/bootstrap.*` |
| `requirements.txt` | Зависимости Python-генераторов | Единый список пакетов без Poetry в v1 | `pip install -r requirements.txt` |
| `.gitignore` | Игнор `.env`, venv, дампов, kubeconfig kind | Не коммитить секреты и артефакты | Автоматически |

---

## `compose/` — локальная инфраструктура (Docker Compose)

| Путь | Что | Зачем | Как |
|------|-----|-------|-----|
| `compose/docker-compose.yml` | MinIO, Redpanda, ClickHouse (+ Keeper) | Локальный стенд без Kubernetes (K8s — оркестратор контейнеров) | `docker compose -f compose/docker-compose.yml up -d` |
| `compose/.env.example` | Шаблон переменных окружения | Документировать порты и пароли | Скопировать в `.env` |
| [`compose/README.md`](../compose/README.md) | Запуск, порты, тома (volumes) | Операционная шпаргалка | Следовать чеклисту |

**Бакеты MinIO (S3-совместимое объектное хранилище):** `warehouse`, `clickhouse-backups`, `raw`  
**Порты (см. compose README):** MinIO API `9000`, консоль `9001`, Redpanda Kafka `9092`, админ `9644`, ClickHouse HTTP `8123`/`8124`, native `9002`/`9003`.

---

## `clickhouse/` — ClickHouse (колоночная СУБД для OLAP)

| Путь | Что | Зачем | Как |
|------|-----|-------|-----|
| [`clickhouse/README.md`](../clickhouse/README.md) | Индекс папки CH | Навигация по конфигам и SQL | Читать |
| `clickhouse/docker/` | Конфиги Keeper, кластера, пользователей | Готовность к ReplicatedMergeTree (репликация через ClickHouse Keeper) | Монтируется в контейнер Compose |
| **`clickhouse/sql/`** | **27 runnable SQL-демо** (`01`–`27`) | Собеседование: MergeTree*, TTL, типы, indexes, mutations, JOIN… | `clickhouse-client --multiquery < file.sql` |
| [`docs/clickhouse/`](../docs/clickhouse/) | Тематические статьи по CH | Теория + связь с доменами | См. [`docs/clickhouse/README.md`](clickhouse/README.md) |

---

## `lakehouse/` — Apache Iceberg (открытый табличный формат озера данных)

| Путь | Что | Зачем | Как |
|------|-----|-------|-----|
| [`lakehouse/README.md`](../lakehouse/README.md) | Обзор слоя озера | Связь catalog → Spark → MinIO | Читать |
| `lakehouse/sql/iceberg/` | DDL и демо SQL (`01`–`12`) | Домены, evolution, CoW/MoR, branches, maintenance, metadata | Spark SQL / Trino против REST catalog + MinIO |
| `lakehouse/spark/jobs/` | Stub jobs: ingest, compact, expire snapshots | TransitPulse / SensorGrid пайплайны | Запуск — по README; полного Spark-кластера в v1 нет |
| `lakehouse/trino/catalog/` | `iceberg.properties` | Конфиг коннектора Trino (SQL-движок поверх Iceberg) | Подключить к локальному catalog |
| `lakehouse/catalogs/` | Пример ENV для REST catalog | Метаданные Iceberg на MinIO | `rest-catalog.env.example` |
| [`docs/iceberg/`](iceberg/README.md) | Полный курс Iceberg в репо | Подготовка к собеседованию | См. [`docs/iceberg/README.md`](iceberg/README.md) |

---

## `k8s/` — Kubernetes (манифесты и Helm)

| Путь | Что | Зачем | Как |
|------|-----|-------|-----|
| [`k8s/README.md`](../k8s/README.md) | Обзор K8s-части | Деплой платформы в кластер | Читать |
| `k8s/kind/` | Конфиг кластера kind (Kubernetes in Docker) | Локальный K8s на ноутбуке | См. `k8s/kind/README.md` |
| `k8s/manifests/` | Платформа + Ingress, HPA, StatefulSet, NetPol, RBAC, CronJob, monitoring stubs | Учебный набор для kind | `kubectl apply -f k8s/manifests/` (не мешать SS и Deployment CH) |
| `k8s/helm/polylake/` | Helm chart (шаблоны релизов K8s) | Упаковка платформы | `helm install` (каркас + ingress/hpa/cronjob) |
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
| `domains/` | Описание трёх доменов | Продуктовый контекст | [`domains/README.md`](domains/README.md) |
| `architecture/` | E2E-диаграммы, data-flow, local-first | Большая картина | [`architecture/overview.md`](architecture/overview.md) |
| **`clickhouse/`** | Статьи по ClickHouse | Глубина по OLAP | [`clickhouse/README.md`](clickhouse/README.md) |
| **`iceberg/`** | Статьи по Iceberg | Глубина по lakehouse | [`iceberg/README.md`](iceberg/README.md) |
| **`kubernetes/`** | Статьи по Kubernetes | Деплой и эксплуатация | [`kubernetes/README.md`](kubernetes/README.md) |

---

## `scripts/` — автоматизация

| Путь | Что | Зачем | Как |
|------|-----|-------|-----|
| `bootstrap.ps1` / `.sh` | Каталоги + Compose + ожидание + бакеты/топики | Инфраструктура «одной командой» | Из корня репо |
| `smoke.ps1` / `.sh` | Health-check: MinIO, Redpanda, `SELECT` в CH | Быстрая проверка после bootstrap | После bootstrap |
| `generate-data.ps1` / `.sh` | Обёртка над `run_all.py` | Единый UX Windows/Linux | `-Count`, `-Domain` |

---

## `.github/workflows/`

| Путь | Что | Зачем | Как |
|------|-----|-------|-----|
| `smoke.yml` | CI: `py_compile` генераторов, проверка compose config | Лёгкий CI без полного стека | GitHub Actions на push/PR |

---

## Соглашения

1. **UTF-8** везде.
2. Секреты только в `.env` (не в git).
3. Генераторы пишут в `data/out/`; seeds — в git.
4. Порты и имена сервисов — источник истины в `compose/docker-compose.yml`.
5. Документация — понятный русский; при первом упоминании термина — расшифровка (см. `.cursor/rules/russian-docs-terminology.mdc`).

---

## Отложено (вне v1)

| Путь | Что | Зачем |
|------|-----|-------|
| `terraform/` и облачные провайдеры | Облачный деплой | Phase 5; **Yandex Cloud в v1 не используем** — см. [`architecture/local-vs-cloud.md`](architecture/local-vs-cloud.md) |