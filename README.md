# PolyLake

**PolyLake** — имя **учебной платформы этого репозитория** (не отдельный продукт и не бренд ClickHouse). **Poly** = несколько доменов (**TransitPulse**, **MarketPulse**, **SensorGrid**) на одном стеке; **Lake** = data lake / **lakehouse** (озёрный склад — таблицы на object storage + каталог). Это зонтичное имя локального стенда, а не приложение, которое «открывают» отдельно. В проекте встречается как префикс контейнеров `polylake-…`, Kubernetes namespace `polylake`, Helm chart [`k8s/helm/polylake/`](k8s/helm/polylake/). Подробнее: [`START_HERE.md`](START_HERE.md#что-такое-polylake).

**Стек:** озеро **Apache Iceberg** + горячий **ClickHouse** (OLAP — Online Analytical Processing, быстрые агрегации) + **Kubernetes** + **MinIO** + **Redpanda**.

> **👉 Начните здесь:** [`START_HERE.md`](START_HERE.md) — куда смотреть, что поднять, что набрать руками за первые 2–3 часа.

GitHub: [Kotolanchik/ch-ap_ice-k8s](https://github.com/Kotolanchik/ch-ap_ice-k8s)

---

## Стек (кратко)

| Слой | Технология |
|------|------------|
| Object storage | **MinIO** (S3 API) |
| Потоки | **Redpanda** (Kafka API) |
| Озеро | **Apache Iceberg** (`lakehouse/`) |
| OLAP | **ClickHouse** + Keeper (`clickhouse/sql/01`–`27`) |
| Оркестрация | **Kubernetes** / **kind** (`k8s/`); **Airflow** (`--profile analytics`) |
| BI | **Metabase** (`bi/`, profile `analytics`) |

Домены: **TransitPulse** · **MarketPulse** · **SensorGrid**.

---

## Быстрый старт

```powershell
python -m pip install -r requirements.txt
.\scripts\bootstrap.ps1
.\scripts\smoke.ps1
```

Дальше — только по [`START_HERE.md`](START_HERE.md). Порты и Compose: [`compose/README.md`](compose/README.md). Ops: [`docs/operations/day-to-day.md`](docs/operations/day-to-day.md).

---

## Навигация

| Документ | Зачем |
|----------|--------|
| **[`START_HERE.md`](START_HERE.md)** | **Главный вход** — карта «читать / руками», stubs, чеклисты |
| [`docs/study-plan/TRACK.md`](docs/study-plan/TRACK.md) | Линейный учебный план по дням |
| [`docs/PROJECT_MAP.md`](docs/PROJECT_MAP.md) | Карта папок репозитория |
| [`docs/INTERVIEW_CHECKLIST.md`](docs/INTERVIEW_CHECKLIST.md) | Чеклист тем собеседования |
| [`docs/operations/`](docs/operations/README.md) | Эксплуатация стенда |

Структура: `compose/` · `clickhouse/` · `lakehouse/` · `k8s/` · `data/` · `docs/` · `scripts/` · `course/`.

### HTML-учебник

Офлайн-курс **PolyLake Expert Textbook** (русский, стиль [`docs/STYLE_RU.md`](docs/STYLE_RU.md)):

- Обложка: [`course/index.html`](course/index.html)
- Как открыть: [`course/README.md`](course/README.md) — из **корня репо** `python -m http.server 8765`, затем http://127.0.0.1:8765/course/ (не `--directory course`)
- K8s / лабы / собес: главы [`10`](course/chapters/10-kubernetes-polylake.html) · [`11`](course/chapters/11-labs-map.html) · [`12`](course/chapters/12-interview-matrix.html)

---

## Статус v1

| Фаза | Статус |
|------|--------|
| Compose + ClickHouse SQL 01–30 | ✅ (+ HA multi-shard/quorum; TTL→cold) |
| Iceberg SQL + Spark/Trino e2e | ✅ Compose; см. RUN_LOG |
| Data Vault 2.0 / Airflow / Metabase | ✅ profile `analytics`; `docs/datavault`, `airflow/`, `bi/` |
| kind / manifests / Helm | ✅ coexist + safe manifests; full Deploy отдельно |
| HTML-курс `course/` | ✅ 12 глав |
| Облако | 🔲 отложено (local-first) |
