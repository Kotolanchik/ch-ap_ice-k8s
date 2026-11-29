# PolyLake

**Локальная аналитическая платформа** на Iceberg + ClickHouse + Kubernetes + MinIO + Redpanda.  
**Local-first analytical lakehouse** — three domain pipelines, offline demos, interview-ready architecture.

> GitHub: [@Kotolanchik](https://github.com/Kotolanchik) · Repo: `ch-ap_ice-k8s`

---

## Overview / Обзор

PolyLake объединяет **озеро данных (Iceberg на MinIO)** и **OLAP-слой (ClickHouse)** с потоковой доставкой через **Redpanda (Kafka API)**. Всё поднимается локально через Docker Compose; Kubernetes — следующий этап (kind/k3s).

| Domain | RU | Focus |
|--------|----|--------|
| **TransitPulse** | Мобильность | поездки, ТС, остановки, тарифы |
| **MarketPulse** | Маркетплейс | заказы, продавцы, SKU, цены, словари |
| **SensorGrid** | IoT | устройства, телеметрия, TTL hot/cold |

---

## Stack

| Layer | Technology |
|-------|------------|
| Object storage / warehouse | **MinIO** (S3 API) |
| Streaming | **Redpanda** (Kafka-compatible, single-node) |
| Lakehouse tables | **Apache Iceberg** (planned writers → warehouse bucket) |
| OLAP | **ClickHouse** (1–2 nodes + Keeper) |
| Orchestration (phase 2) | **Kubernetes** (kind) |
| Generators | **Python** (Faker, boto3, clickhouse-connect) |

---

## Быстрый старт / Bootstrap

### Prerequisites

- Docker Desktop (Compose v2)
- Python 3.10+
- PowerShell 7+ *или* bash

### Steps

```powershell
# 1. Клонировать / открыть репозиторий
cd ch-ap_ice-k8s

# 2. Python deps для генераторов
python -m pip install -r requirements.txt

# 3. Поднять инфраструктуру
.\scripts\bootstrap.ps1
# Linux/macOS: ./scripts/bootstrap.sh

# 4. Smoke-check
.\scripts\smoke.ps1

# 5. Сгенерировать демо-данные
.\scripts\generate-data.ps1 -Count 100
```

Seeds уже лежат в `data/seeds/` — демо работает **offline** без генераторов.

Compose details: [`compose/README.md`](compose/README.md)

---

## Структура репозитория / Structure

```
ch-ap_ice-k8s/
├── README.md
├── requirements.txt
├── .gitignore
├── .github/workflows/smoke.yml
├── compose/                 # Docker Compose: MinIO, Redpanda, ClickHouse
├── clickhouse/docker/       # CH configs (Keeper, users)
├── data/
│   ├── generators/          # Python event generators
│   └── seeds/               # Offline sample JSON/CSV
├── docs/
│   ├── PROJECT_MAP.md
│   ├── INTERVIEW_CHECKLIST.md
│   ├── domains/             # TransitPulse / MarketPulse / SensorGrid
│   └── architecture/        # Overview, data-flow, local-vs-cloud
└── scripts/                 # bootstrap / smoke / generate-data
```

Полная карта: [`docs/PROJECT_MAP.md`](docs/PROJECT_MAP.md)

---

## Domains

- [TransitPulse](docs/domains/transitpulse.md) — mobility
- [MarketPulse](docs/domains/marketpulse.md) — marketplace
- [SensorGrid](docs/domains/sensorgrid.md) — IoT telemetry

---

## Статус фаз / Phase status

| Phase | Scope | Status |
|-------|--------|--------|
| **0** | Docs, generators, seeds, compose scaffold | ✅ Done |
| **1** | Local Compose: MinIO + Redpanda + ClickHouse (+ Keeper) | ✅ Compose ready — run `scripts/bootstrap` |
| **2** | Iceberg warehouse + CH `iceberg()` / Spark-Trino stubs | 🟡 Stubs + docs (REST catalog / Spark jobs not fully wired) |
| **3** | Domain DDL, MV, TTL demos, dictionaries SQL | ✅ `clickhouse/sql/01–15` + benchmarks |
| **4** | kind/k8s manifests + Helm skeleton | 🟡 Skeletons + exhaustive docs |
| **5** | Cloud path (optional; **no Yandex Cloud in v1**) | 🔲 Deferred |

### Push to GitHub

```powershell
# Already done in initial release if remote exists; otherwise:
gh repo create Kotolanchik/ch-ap_ice-k8s --public --source=. --remote=origin --push
```

---

## Interview prep

См. [`docs/INTERVIEW_CHECKLIST.md`](docs/INTERVIEW_CHECKLIST.md) — TTL, MergeTree, MV, projections, Iceberg, K8s.

---

## License / Notes

Учебный / портфолио-проект. Local-first: **без Yandex Cloud в v1** — см. [`docs/architecture/local-vs-cloud.md`](docs/architecture/local-vs-cloud.md).
