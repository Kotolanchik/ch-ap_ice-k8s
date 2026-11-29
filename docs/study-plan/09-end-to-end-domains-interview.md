# Фаза 09 — Сквозные домены и mock interview

## Цель фазы

Собрать **цельную историю PolyLake** по трём доменам; прогнать кросс-стековые лаборатории; отрепетировать ответы как на техническом собеседовании (ClickHouse ≫ Iceberg ≫ Kubernetes).

## Почему эта фаза сейчас

Все зависимости закрыты: ты умеешь **hot path** (горячий путь — низкая задержка в ClickHouse), **cold path** (холодный путь — дешёвое долгое хранение в Iceberg) и платформу. Здесь нет «новой теории ради теории» — только синтез, пробелы и давление таймера.

---

## Чеклист тем

- [ ] E2E рассказ архитектуры 10–15 мин
- [ ] Лаба TransitPulse: Kafka → CH → Iceberg expire
- [ ] Лаба MarketPulse: Dictionary + RMT + schema evolution в озере
- [ ] Лаба SensorGrid: TTL + arrays + compact
- [ ] Сравнение паттернов между доменами
- [ ] Mock interview по чеклисту
- [ ] Список личных пробелов (🟡/❌) и план дожима

---

## Точные файлы (сквозные якоря)

| Путь | Роль |
|------|------|
| [`docs/architecture/overview.md`](../architecture/overview.md) | Картина целиком |
| [`docs/architecture/data-flow.md`](../architecture/data-flow.md) | Потоки |
| [`docs/domains/README.md`](../domains/README.md) | Конвенции |
| [`docs/domains/transitpulse.md`](../domains/transitpulse.md) | TransitPulse |
| [`docs/domains/marketpulse.md`](../domains/marketpulse.md) | MarketPulse |
| [`docs/domains/sensorgrid.md`](../domains/sensorgrid.md) | SensorGrid |
| [`docs/iceberg/use-cases-by-domain.md`](../iceberg/use-cases-by-domain.md) | Озеро по доменам |
| [`docs/INTERVIEW_CHECKLIST.md`](../INTERVIEW_CHECKLIST.md) | Финальный чеклист |
| [`docs/clickhouse/README.md`](../clickhouse/README.md) | Чеклист CH внизу файла |
| [`docs/iceberg/README.md`](../iceberg/README.md) | Чеклист Iceberg |
| [`docs/kubernetes/README.md`](../kubernetes/README.md) | Чеклист K8s |
| [`TRACK.md`](TRACK.md) | Отметить завершение трека |

### Runnable якоря по доменам

| Домен | ClickHouse | Iceberg | K8s |
|-------|------------|---------|-----|
| TransitPulse | `12_kafka_pipeline.sql`, Collapsing `14`/`16` | `01`, `05`, `expire_transitpulse_snapshots.py` | ingest + expire narratives |
| MarketPulse | `02` RMT, `11` dict, `19` bloom | `02`, `04` schema | **HPA** (Horizontal Pod Autoscaler — автомасштаб) clicks |
| SensorGrid | `04`–`09` TTL, `17` Graphite, `27` arrays, `22` async | `03`, `09`, `compact_sensorgrid.py` | `cronjob-compact.yaml` |

---

## Hands-on — сквозные лаборатории

### Лаба 1 — Рассказ архитектуры (без ноутбука)

Включи таймер **12 минут**. Расскажи:

1. Зачем PolyLake (local-first lakehouse).
2. Hot vs cold.
3. Роль MinIO, Redpanda, CH, Iceberg, K8s.
4. Один пример на каждый домен.

Запиши слабые места → вернись в нужную фазу.

### Лаба 2 — TransitPulse E2E (на стенде)

1. Compose up + smoke (фаза 00).
2. `12_kafka_pipeline.sql` + generate transitpulse.
3. Покажи `system.parts` / consumer-логику словами.
4. Открой Iceberg DDL `01` + time travel `05` (run/dry-run).
5. Объясни `expire_transitpulse_snapshots.py` и когда CronJob.
6. **Артефакт:** ½ страницы «путь поездки от события до озера».

### Лаба 3 — MarketPulse E2E

1. `02_replacing_mergetree.sql` + `11_dictionaries.sql` + фрагмент `19`.
2. Iceberg `02` + `04` schema evolution.
3. **Вопрос себе:** как синхронизировать «актуальный статус» в CH с историей в Iceberg?
4. K8s: зачем HPA на click consumers (`hpa.yaml`).

### Лаба 4 — SensorGrid E2E

1. Выбери 2 TTL-скрипта (`04`/`07`/`09`) + `17` или `27` + `22`.
2. Iceberg `03` + `09` **maintenance** (обслуживание) + `compact_sensorgrid.py`.
3. Покажи `cronjob-compact.yaml`: Forbid, schedule.
4. **Артефакт:** политика хранения (7d hot / 30d / cold) — одна схема.

### Лаба 5 — Сравнительная матрица

Заполни и выучи:

| Паттерн | TransitPulse | MarketPulse | SensorGrid |
|---------|--------------|-------------|------------|
| Ingest | | | |
| Дедуп / upsert | | | |
| Агрегаты | | | |
| TTL / retention | | | |
| Озеро | | | |
| K8s job | | | |

---

## Mock interview — банк вопросов

Отвечай вслух; цель — 60–90 секунд на вопрос, 3–5 мин на «системный».

### ClickHouse

1. PRIMARY KEY vs ORDER BY.
2. Parts / merges / granules.
3. Все виды TTL — перечислить и один пример SensorGrid.
4. Mutation vs lightweight DELETE vs RMT tombstone.
5. MV vs Projection.
6. Kafka engine + MV: семантика доставки.
7. Keeper: зачем.
8. Playbook медленного запроса.

### Iceberg

1. Metadata chain.
2. Catalog роль.
3. CoW vs MoR.
4. Time travel + цена хранения snapshots.
5. Partition evolution.
6. Maintenance trio: compact / expire / orphan.
7. Почему не заменить CH озером и наоборот.

### Kubernetes

1. StatefulSet для CH.
2. CronJob compact + Forbid.
3. HPA границы.
4. Probes.
5. NetworkPolicy к MinIO.
6. Compose vs kind: когда что.

### Поведенческие / продуктовые

1. «Расскажи о проекте PolyLake» (2 мин elevator).
2. «Самое сложное в lakehouse?»
3. «Что бы довёл до ✅ из 🟡?»

---

## Self-check перед «днём X»

Пройди чеклисты в конце:

- [`docs/clickhouse/README.md`](../clickhouse/README.md) — секция «Чеклист перед собеседованием»
- [`docs/iceberg/README.md`](../iceberg/README.md) — «Чеклист собеседования»
- [`docs/kubernetes/README.md`](../kubernetes/README.md) — «Чеклист собеседования»
- Весь [`INTERVIEW_CHECKLIST.md`](../INTERVIEW_CHECKLIST.md)

Отметь:

| Уровень | Критерий |
|---------|----------|
| Ready | Можешь вести 15-мин архитектуру + глубокий CH |
| Almost | CH ок, Iceberg/K8s с подсказками |
| Gap | Вернись в фазы 01–04 или 05–08 по матрице пробелов |

---

## Exit criteria (конец учебного плана)

- [ ] Три доменные лабы законспектированы
- [ ] Матрица паттернов заполнена
- [ ] ≥1 полный mock (час) с таймером
- [ ] INTERVIEW_CHECKLIST просмотрен целиком; личные пробелы выписаны
- [ ] Elevator pitch PolyLake записан (текст или голос)

**Дальше:** точечный дожим 🟡 тем; повтор SQL перед интервью; не начинай облачный Phase 5 — он вне v1.
