# TRACK — линейный чеклист PolyLake

Один путь от нуля до mock interview. Отмечай `- [ ]` → `- [x]`. Оценки часов — ориентир; важнее **exit criteria** фазы.

**Порядок приоритета:** ориентация + **bootstrap** (первичная инициализация стенда) → **глубина ClickHouse** → **Iceberg** → **Kubernetes** → синтез.

Связанные фазы: [`README.md`](README.md) · `00`–`09`.

---

## Неделя 0–1 — Ориентация и фундамент CH (~12–18 ч)

### День 1–2 · Фаза 00 (~4–6 ч)

- [ ] Прочитать [`00-orientation.md`](00-orientation.md)
- [ ] `pip install -r requirements.txt`
- [ ] `scripts/bootstrap` + `scripts/smoke`
- [ ] Изучить порты в `compose/README.md`
- [ ] Просмотреть `docs/PROJECT_MAP.md`, `architecture/overview.md`, `data-flow.md`
- [ ] Прочитать `docs/domains/*.md` (обзорно)
- [ ] Seeds: `data/seeds/README.md`; опц. `generate-data`
- [ ] `SELECT version()` в ClickHouse
- [ ] **Exit 00** выполнен

### День 3–5 · Фаза 01 (~8–12 ч)

- [ ] [`01-clickhouse-foundations.md`](01-clickhouse-foundations.md)
- [ ] Docs: `architecture`, `data-types`, `indexes`, `partitioning-and-keys`
- [ ] SQL: `01`, `18`, `19` (+ фрагмент `13` / parts)
- [ ] Черновик DDL ключей для 3 доменов
- [ ] **Exit 01** выполнен

---

## Неделя 2 — TTL, мутации, движки (~14–18 ч)

### День 6–7 · Фаза 02 (~6–8 ч)

- [ ] [`02-clickhouse-ttl-partitions-mutations.md`](02-clickhouse-ttl-partitions-mutations.md)
- [ ] Docs: `ttl-complete`, `mutations-and-deletes`
- [ ] SQL: `04`–`09`, `20`, `26`
- [ ] Политика хранения SensorGrid на бумаге
- [ ] **Exit 02** выполнен

### День 8–10 · Фаза 03 (часть 1) (~6–8 ч)

- [ ] [`03-clickhouse-engines-mv-projections-dicts.md`](03-clickhouse-engines-mv-projections-dicts.md) — движки
- [ ] Docs: `mergetree-family`
- [ ] SQL: `02`, `03`, `14`, `15`, `16`, `17`
- [ ] Матрица движков заполнена

### День 11–12 · Фаза 03 (часть 2) (~4–6 ч)

- [ ] Docs: MV, projections, dictionaries, joins, window, inserts
- [ ] SQL: `10`, `11`, `21`, `22`, `27`
- [ ] Устный ответ MV vs Projection (TransitPulse)
- [ ] **Exit 03** выполнен

---

## Неделя 3 — CH integrations + старт Iceberg (~12–16 ч)

### День 13–15 · Фаза 04 (~6–8 ч)

- [ ] [`04-clickhouse-cluster-kafka-admin-iceberg-read.md`](04-clickhouse-cluster-kafka-admin-iceberg-read.md)
- [ ] Docs: kafka-engine, keeper, system-tables, backups, security, iceberg-read
- [ ] SQL: `12`, `13`, `23`, `25`; разбор `24`
- [ ] Pipeline TransitPulse: generate + наблюдение
- [ ] Мост к Iceberg сформулирован
- [ ] **Exit 04** выполнен
- [ ] Промежуточно: ClickHouse в `INTERVIEW_CHECKLIST` ≥70%

### День 16–17 · Фаза 05 (~6–8 ч)

- [ ] [`05-iceberg-foundations.md`](05-iceberg-foundations.md)
- [ ] Docs: overview, architecture, catalog, first-table, acid intro, file-formats, use-cases
- [ ] SQL: `01`–`03` (+ обзор `11`, `12`); ENV REST catalog
- [ ] Metadata chain нарисована
- [ ] **Exit 05** выполнен

---

## Неделя 4 — Iceberg глубина + maintenance (~13–17 ч)

### День 18–20 · Фаза 06 (~8–10 ч)

- [ ] [`06-iceberg-mutations-partitions-time-travel-branches.md`](06-iceberg-mutations-partitions-time-travel-branches.md)
- [ ] Docs: schema/partition evolution, row-level, time-travel, branching, metadata, clustering, concurrency
- [ ] SQL: `04`–`08`, `10`–`12`
- [ ] CoW/MoR (Copy-on-Write / Merge-on-Read) таблица + time travel рассказ
- [ ] **Exit 06** выполнен

### День 21–22 · Фаза 07 (~5–7 ч)

- [ ] [`07-iceberg-maintenance-engines-ch-integration.md`](07-iceberg-maintenance-engines-ch-integration.md)
- [ ] Docs: compaction, spark, trino, clickhouse-iceberg
- [ ] SQL `09` + 3 spark jobs; превью `cronjob-compact.yaml`
- [ ] Hot/cold рассказ SensorGrid
- [ ] **Exit 07** выполнен

---

## Неделя 5 — Kubernetes (~8–12 ч)

### День 23–26 · Фаза 08

- [ ] [`08-kubernetes-platform.md`](08-kubernetes-platform.md)
- [ ] Docs: kind → pods → statefulset → services → config → HPA → CronJob → RBAC → netpol → helm → troubleshooting
- [ ] kind up **или** полный разбор манифестов с конспектом
- [ ] Пройти `k8s/manifests/*` и `k8s/helm/polylake/`
- [ ] Связка CronJob ↔ compact jobs
- [ ] **Exit 08** выполнен

---

## Неделя 6 — Синтез и собеседование (~6–10 ч)

### День 27–30 · Фаза 09

- [ ] [`09-end-to-end-domains-interview.md`](09-end-to-end-domains-interview.md)
- [ ] Лаба архитектуры 12 мин
- [ ] E2E TransitPulse
- [ ] E2E MarketPulse
- [ ] E2E SensorGrid
- [ ] Сравнительная матрица доменов
- [ ] Mock interview ≥60 мин
- [ ] Полный проход `INTERVIEW_CHECKLIST.md`
- [ ] Elevator pitch записан
- [ ] **Exit 09** выполнен

---

## Сводка часов

| Блок | Часы |
|------|------|
| 00 Orientation | 4–6 |
| 01–04 ClickHouse | 28–38 |
| 05–07 Iceberg | 19–25 |
| 08 Kubernetes | 8–12 |
| 09 Interview | 6–10 |
| **Итого** | **≈ 65–90** |

Интенсив: сжатие недель 1–6 в 3–4 календарные при 3–4 ч/день.

---

## Правило пропуска

| Ситуация | Действие |
|----------|----------|
| Нет Spark для Iceberg SQL | Dry-run + док; статус 🟡; не блокируй трек |
| kind не встаёт | Разбор YAML + статьи; подними Compose для CH-лаб |
| Мало времени до собеса | Приоритет: 00 → 01–03 → 04 (`12`,`13`) → 05 architecture → 09 mock; K8s обзорно |

---

## Прогресс (кратко)

| Фаза | Done? | Дата |
|------|-------|------|
| 00 | | |
| 01 | | |
| 02 | | |
| 03 | | |
| 04 | | |
| 05 | | |
| 06 | | |
| 07 | | |
| 08 | | |
| 09 | | |
