# PolyLake

**Локальная аналитическая платформа — lakehouse (озёрный склад — таблицы на object storage + каталог):** озеро данных на **Apache Iceberg** (открытый табличный формат с версионируемыми снимками) + слой **ClickHouse** (колоночная СУБД для OLAP — аналитика в реальном времени) + оркестрация **Kubernetes (K8s)** + объектное хранилище **MinIO** (API, совместимый с S3) + потоки **Redpanda** (брокер с протоколом Kafka).

> GitHub: [@Kotolanchik](https://github.com/Kotolanchik) · Репозиторий: `ch-ap_ice-k8s`

---

## Обзор

PolyLake объединяет **холодное озеро (Iceberg на MinIO)** и **горячий OLAP (ClickHouse)** с доставкой событий через **Redpanda**. Для разработки всё поднимается через **Docker Compose**; для деплоя — манифесты и Helm в `k8s/`.

| Домен | Область | Фокус данных |
|--------|---------|----------------|
| **TransitPulse** | Мобильность | поездки, ТС, остановки, тарифы |
| **MarketPulse** | Маркетплейс | заказы, продавцы, SKU, цены, словари |
| **SensorGrid** | IoT | устройства, телеметрия, TTL hot/cold |

---

## Стек

| Слой | Технология |
|------|------------|
| Объектное хранилище | **MinIO** (S3 API) |
| Потоковая шина | **Redpanda** (совместимость с Kafka, без ZooKeeper) |
| Таблицы озера | **Apache Iceberg** — writers в `lakehouse/` |
| OLAP | **ClickHouse** (1–2 узла + **ClickHouse Keeper** для репликации) |
| Оркестрация | **Kubernetes** (локально — **kind**, Kubernetes in Docker) |
| Генераторы данных | **Python** (Faker, boto3, clickhouse-connect) |

---

## Быстрый старт

### Требования

- Docker Desktop (Compose v2)
- Python 3.10+
- PowerShell 7+ или bash

### Шаги

**bootstrap (первичная инициализация)** поднимает стенд; **smoke (дымовая проверка)** — быстрая проверка после старта:

```powershell
cd ch-ap_ice-k8s
python -m pip install -r requirements.txt
.\scripts\bootstrap.ps1
.\scripts\smoke.ps1
.\scripts\generate-data.ps1 -Count 100
```

Готовые выборки лежат в `data/seeds/` — демо работает **офлайн** без генераторов.

Подробности Compose: [`compose/README.md`](compose/README.md)  
Практика «стек уже поднят»: [`docs/operations/README.md`](docs/operations/README.md) (ClickHouse, MinIO, Redpanda, stub (заглушка) jobs Spark/Trino, kind)

---

## Структура репозитория

```
ch-ap_ice-k8s/
├── README.md
├── requirements.txt
├── compose/                    # MinIO, Redpanda, ClickHouse (локально)
├── clickhouse/
│   ├── docker/                 # Конфиги CH и Keeper
│   └── sql/                    # Runnable SQL-демо 01–27
├── lakehouse/                  # Iceberg: SQL 01–12, Spark stubs, Trino catalog
├── k8s/                        # kind, manifests (+Ingress/HPA/monitoring), Helm
├── data/
│   ├── generators/
│   └── seeds/
├── docs/
│   ├── PROJECT_MAP.md
│   ├── INTERVIEW_CHECKLIST.md
│   ├── study-plan/             # Учебный план к собеседованию (фазы 00–09)
│   ├── operations/             # Практическая эксплуатация стенда
│   ├── clickhouse/             # Темы ClickHouse
│   ├── iceberg/                # Темы Iceberg
│   ├── kubernetes/             # Темы Kubernetes
│   ├── domains/
│   └── architecture/
└── scripts/                    # bootstrap / smoke / generate-data
```

Полная карта: [`docs/PROJECT_MAP.md`](docs/PROJECT_MAP.md)

---

## Домены

- [TransitPulse](docs/domains/transitpulse.md) — мобильность
- [MarketPulse](docs/domains/marketpulse.md) — маркетплейс
- [SensorGrid](docs/domains/sensorgrid.md) — IoT-телеметрия

---

## Статус фаз

| Фаза | Объём | Статус |
|------|--------|--------|
| **0** | Документация, генераторы, seed (начальное наполнение данными), compose | ✅ Готово |
| **1** | Compose: MinIO + Redpanda + ClickHouse (+ Keeper) | ✅ Запуск через `scripts/bootstrap` |
| **2** | Iceberg: docs + SQL `01–12` + Spark/Trino stub (заглушка) jobs | 🟡 Контент полный; e2e Spark-кластер не поднят |
| **3** | ClickHouse interview track | ✅ `clickhouse/sql/01–27` + полный `docs/clickhouse/` |
| **4** | kind, манифесты (**Ingress** — входной трафик; **HPA** — автомасштаб подов; SS/monitoring), Helm | 🟡 Apply-ready stub (заглушка) манифесты + полный `docs/kubernetes/` |
| **5** | Облачный путь (опционально) | 🔲 Отложено; **без Yandex Cloud в v1** |

---

## Подготовка к собеседованию / обучение

| Материал | Зачем |
|----------|--------|
| **[`docs/study-plan/`](docs/study-plan/README.md)** | Пошаговый учебный план: порядок тем, ссылки на реальные файлы, лабы, TRACK по неделям |
| [`docs/INTERVIEW_CHECKLIST.md`](docs/INTERVIEW_CHECKLIST.md) | Чеклист тем CH / Iceberg / K8s со статусами **✅ покрыто** / **🟡 заготовка** / **❌ нет в репо** |
| [`docs/PROJECT_MAP.md`](docs/PROJECT_MAP.md) | Карта репозитория «что / где / зачем» |

Рекомендуемый старт обучения: [`docs/study-plan/00-orientation.md`](docs/study-plan/00-orientation.md) → линейный чеклист [`docs/study-plan/TRACK.md`](docs/study-plan/TRACK.md).

---

## Заметки

Учебный / портфолио-проект. Политика **local-first**: см. [`docs/architecture/local-vs-cloud.md`](docs/architecture/local-vs-cloud.md).