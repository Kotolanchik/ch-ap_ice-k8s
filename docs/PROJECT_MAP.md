# PROJECT_MAP — что / где / зачем / как

Карта репозитория PolyLake. Каждый крупный путь описан по схеме **What / Where / Why / How**.

---

## Root

| Path | What | Why | How |
|------|------|-----|-----|
| `README.md` | Обзор проекта, стек, bootstrap | Точка входа для людей и рекрутеров | Читать → `scripts/bootstrap.*` |
| `requirements.txt` | Зависимости генераторов | Единый pip-lock без poetry в v1 | `pip install -r requirements.txt` |
| `.gitignore` | Игнор .env, venv, dumps, kind kubeconfig | Не коммитить секреты и артефакты | Автоматически |

---

## `compose/`

| Path | What | Why | How |
|------|------|-----|-----|
| `compose/docker-compose.yml` | MinIO, Redpanda, ClickHouse(+Keeper) | Local infra без K8s | `docker compose -f compose/docker-compose.yml up -d` |
| `compose/.env.example` | Шаблон переменных | Документировать порты/пароли | `cp .env.example .env` |
| `compose/README.md` | up/down, порты, volumes | Операционка Compose | Следовать чеклисту |

**Buckets (MinIO):** `warehouse`, `clickhouse-backups`, `raw`  
**Ports:** MinIO API `9000`, Console `9001`, Redpanda Kafka `9092`, Admin `9644`, CH HTTP `8123`/`8124`, native `9002`/`9003` (см. compose README — native порт сдвинут, чтобы не конфликтовать с MinIO).

---

## `clickhouse/docker/`

| Path | What | Why | How |
|------|------|-----|-----|
| `config.d/` | Keeper / cluster snippets | Multi-node / ReplicatedMergeTree готовность | Монтируется в контейнер |
| `users.d/default-password.xml` | Пустой пароль default (local) | Упростить локальный доступ | Только для dev |
| `README.md` | Как править конфиги | Не ломать volume mounts | Правки → recreate container |

---

## `data/generators/`

| Path | What | Why | How |
|------|------|-----|-----|
| `common.py` | Faker seed, MinIO stubs, IO helpers | DRY между доменами | `from common import ...` |
| `transitpulse_gen.py` | Events: trips, vehicles | Демо TransitPulse | `python -m data.generators...` или через `run_all.py` |
| `marketpulse_gen.py` | Orders, products | Демо MarketPulse | то же |
| `sensorgrid_gen.py` | Device telemetry | Демо SensorGrid / TTL | то же |
| `run_all.py` | CLI `--domain --count --out` | Один вход для скриптов CI/smoke | `python data/generators/run_all.py` |
| `README.md` | Примеры запуска | Документация генераторов | — |

**Запуск (из корня репо):**

```bash
python data/generators/run_all.py --domain all --count 50 --out data/out
```

---

## `data/seeds/`

| Path | What | Why | How |
|------|------|-----|-----|
| `transitpulse/*.json|csv` | 10–50 строк | Offline demo без генератора | Копировать / INSERT |
| `marketpulse/*` | То же | То же | То же |
| `sensorgrid/*` | То же | То же | То же |

---

## `docs/`

| Path | What | Why | How |
|------|------|-----|-----|
| `PROJECT_MAP.md` | Этот файл | Навигация по репо | Читать |
| `INTERVIEW_CHECKLIST.md` | Чеклист собеседования | Подготовка CH/Iceberg/K8s | Отмечать чекбоксы |
| `domains/README.md` | Индекс доменов | Обзор трёх доменов | → domain md |
| `domains/transitpulse.md` | Mobility domain | Entities, pipelines, tables | Interview angles |
| `domains/marketpulse.md` | Marketplace | Orders, dicts, prices | — |
| `domains/sensorgrid.md` | IoT | Arrays, TTL, compaction | — |
| `architecture/overview.md` | E2E mermaid | Большая картина | — |
| `architecture/data-flow.md` | Kafka → Iceberg/CH | Пути данных | — |
| `architecture/local-vs-cloud.md` | Local-first policy | Нет YC в v1 | — |

---

## `scripts/`

| Path | What | Why | How |
|------|------|-----|-----|
| `bootstrap.ps1` / `.sh` | dirs + compose up + wait + buckets/topics | Один клик infra | Запуск из корня |
| `smoke.ps1` / `.sh` | Health: MinIO, Redpanda, CH SELECT | Быстрая проверка | После bootstrap |
| `generate-data.ps1` / `.sh` | Обёртка над `run_all.py` | Единый UX Windows/Linux | `-Count`, `-Domain` |

---

## `.github/workflows/`

| Path | What | Why | How |
|------|------|-----|-----|
| `smoke.yml` | PR/push: py_compile generators, compose config | Лёгкий CI без полного stack | GitHub Actions |

---

## Планируемые (ещё не в scaffold)

| Path | What | Why |
|------|------|-----|
| `k8s/` | kind manifests | Phase 4 |
| `clickhouse/sql/` | DDL доменов | Phase 3 |
| `iceberg/` | Spark/Flink/pyiceberg writers | Phase 2 |
| `terraform/` / cloud | Cloud path | Phase 5, deferred |

---

## Conventions

1. **UTF-8** везде.
2. Секреты только в `.env` (не в git).
3. Generators пишут в `data/out/` (gitignore); seeds — в git.
4. Порты и имена сервисов — source of truth в `compose/docker-compose.yml`.
