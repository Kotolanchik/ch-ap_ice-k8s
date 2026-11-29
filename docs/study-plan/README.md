# Учебный план PolyLake — подготовка к собеседованию

Пошаговый трек по проекту **PolyLake** (локальная **lakehouse** (озеро данных — связка озёрного хранилища и вычислительного SQL-слоя) + горячий OLAP). Цель — уверенно объяснять стек **ClickHouse** (колоночная СУБД для OLAP — аналитика по большим объёмам) + **Apache Iceberg** (открытый табличный формат озера с версионируемыми снимками) + **Kubernetes (K8s)** (оркестратор контейнеров) на трёх доменах продукта.

| Домен | Предметная область | Зачем в упражнениях |
|-------|--------------------|---------------------|
| **TransitPulse** | Мобильность (поездки, ТС, тарифы) | Kafka → MV, Collapsing, time travel поездок |
| **MarketPulse** | Маркетплейс (заказы, SKU, цены) | Dictionaries, ReplacingMergeTree, schema evolution |
| **SensorGrid** | IoT-телеметрия | TTL hot/cold, arrays, Graphite, **compaction** (компактация) |

---

## Зачем этот план

- [`docs/INTERVIEW_CHECKLIST.md`](../INTERVIEW_CHECKLIST.md) — **что** знать (чеклист тем).
- **Этот каталог** — **в каком порядке** учить и **какие файлы открывать**, без угадывания следующего шага.
- Каждый шаг ссылается на **реальные** пути репозитория: `docs/`, `clickhouse/sql/`, `lakehouse/`, `k8s/`, `compose/`, `data/`.

Приоритет глубины (решение проекта): **ClickHouse ≫ Iceberg ≫ Kubernetes**, но сначала короткая ориентация и **bootstrap** (первичный запуск — скрипты, тома, бакеты и топики), чтобы лаборатории реально запускались.

---

## Как пользоваться

1. Открой [`TRACK.md`](TRACK.md) — линейный чеклист по дням/неделям.
2. Иди по фазам `00` → `09`; не перескакивай через зависимости (они объяснены в каждом файле).
3. В фазе: прочитай теорию → запусти SQL/манифест → ответь на self-check → отметь exit criteria.
4. Параллельно отмечай личную уверенность в [`INTERVIEW_CHECKLIST.md`](../INTERVIEW_CHECKLIST.md).
5. Перед «днём собеса» пройди [`09-end-to-end-domains-interview.md`](09-end-to-end-domains-interview.md).

### Соглашения в текстах плана

- Первое упоминание термина/аббревиатуры — полная форма + короткое пояснение в скобках.
- Команды и пути — как в репозитории; пояснения — по-русски.
- Статусы артефактов как в чеклисте: **✅** покрыто (док + демо), **🟡** заготовка, **❌** нет в репо.

---

## Структура фаз

| Файл | Содержание | Оценка |
|------|------------|--------|
| [`00-orientation.md`](00-orientation.md) | Карта репо, Compose, seed (фикстуры), data-flow | 4–6 ч |
| [`01-clickhouse-foundations.md`](01-clickhouse-foundations.md) | Архитектура, MergeTree, типы, PK | 8–12 ч |
| [`02-clickhouse-ttl-partitions-mutations.md`](02-clickhouse-ttl-partitions-mutations.md) | TTL, партиции, мутации | 6–8 ч |
| [`03-clickhouse-engines-mv-projections-dicts.md`](03-clickhouse-engines-mv-projections-dicts.md) | Семейство движков, MV, проекции, словари | 8–10 ч |
| [`04-clickhouse-cluster-kafka-admin-iceberg-read.md`](04-clickhouse-cluster-kafka-admin-iceberg-read.md) | Kafka, Keeper, admin, чтение Iceberg | 6–8 ч |
| [`05-iceberg-foundations.md`](05-iceberg-foundations.md) | Зачем Iceberg, архитектура, catalog (каталог), DDL | 6–8 ч |
| [`06-iceberg-mutations-partitions-time-travel-branches.md`](06-iceberg-mutations-partitions-time-travel-branches.md) | CoW/MoR, партиции, time travel (путешествие во времени), branches | 8–10 ч |
| [`07-iceberg-maintenance-engines-ch-integration.md`](07-iceberg-maintenance-engines-ch-integration.md) | maintenance (обслуживание), Spark/Trino, CH ↔ Iceberg | 5–7 ч |
| [`08-kubernetes-platform.md`](08-kubernetes-platform.md) | kind, **manifest** (манифесты), Helm (чарты), ops | 8–12 ч |
| [`09-end-to-end-domains-interview.md`](09-end-to-end-domains-interview.md) | Сквозные лабы + mock interview | 6–10 ч |

**Итого:** ориентировочно **65–90 часов** (≈ 8–12 недель по 6–10 ч/нед. или интенсив 3–4 недели).

---

## Предварительные требования

| Требование | Зачем |
|------------|-------|
| Docker Desktop (Compose v2) | Локальный стенд без K8s |
| Python 3.10+ | Генераторы в `data/generators/` |
| PowerShell 7+ или bash | `scripts/bootstrap.*`, `smoke.*` (скрипты дымовой проверки), `generate-data.*` |
| Базовый SQL (SELECT/JOIN/GROUP BY) | Все демо ClickHouse и Iceberg |
| Знакомство с контейнерами (желательно) | Фаза 08; до неё достаточно Compose |

Не обязательно заранее знать ClickHouse, Iceberg или Kubernetes — план учит с нуля по материалам репо.

---

## Рекомендуемый недельный ритм

| День | Фокус | Часы |
|------|-------|------|
| Пн–Вт | Теория фазы (статьи в `docs/`) | 2–3 |
| Ср–Чт | hands-on (практика — SQL / jobs / манифесты) | 2–4 |
| Пт | Self-check + вопросы из конца статей | 1–2 |
| Сб (опц.) | Продуктовый сценарий по домену | 1–2 |

**Правило:** не начинай следующую фазу, пока не выполнены **exit criteria** текущей. Если SQL «жёлтый» (нужен внешний Spark) — прочитай доку, проговори вслух сценарий и отметь 🟡, не блокируй весь трек.

---

## Как домены появляются в упражнениях

```
События (generators / seed — фикстуры данных)
        │
        ▼
   Redpanda topics          ← TransitPulse ingest (фаза 04)
        │
        ▼
 ClickHouse hot path (горячий путь — OLAP и витрины в CH)  ← фазы 01–04
        │
        ▼
 Iceberg cold path (холодный путь — долгое озеро на MinIO)  ← фазы 05–07
        │
        ▼
 K8s: CronJob compact, HPA (автомасштабирование подов)  ← фаза 08
```

В фазе 09 собираешь один рассказ на 10–15 минут: «как PolyLake обслуживает TransitPulse / MarketPulse / SensorGrid от события до витрины и озера».

---

## Быстрый старт первой недели

1. [`00-orientation.md`](00-orientation.md) — bootstrap, smoke и seeds.
2. Начать [`01-clickhouse-foundations.md`](01-clickhouse-foundations.md) — `01`, `18`, `19` SQL.
3. Отметить прогресс в [`TRACK.md`](TRACK.md).

Карта репозитория: [`../PROJECT_MAP.md`](../PROJECT_MAP.md).
