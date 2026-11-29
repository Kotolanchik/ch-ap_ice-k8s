# Фаза 06 — Iceberg: мутации, партиции, time travel (путешествие во времени), branches

## Цель фазы

Уверенно говорить про **schema evolution** (эволюция схемы без переписывания всех файлов), **hidden partitioning** и evolution спецификации, **CoW vs MoR** (Copy-on-Write / Merge-on-Read — стратегии row-level updates/deletes), **time travel** (путешествие во времени по снимку) / rollback, **branch** (ветка) / **tag** (метка на снимке), metadata tables и clustering/Z-order.

## Почему эта фаза сейчас

Все эти фичи опираются на **snapshot** (снимок — зафиксированная версия таблицы) и metadata chain (фаза 05). Time travel без понимания snapshot — заучивание синтаксиса. CoW/MoR без ACID intro — путаница с «как в Postgres UPDATE». **Branch** (ветка — именованный указатель на цепочку снимков) логично после snapshots. **Maintenance** (обслуживание — expire и compact) — **после**, иначе непонятно, что именно чистим (фаза 07).

---

## Чеклист тем

- [ ] Schema evolution: add/rename/reorder/type widen
- [ ] Partition evolution / hidden partitioning
- [ ] Row-level: MERGE, DELETE; **CoW** (Copy-on-Write) vs **MoR** (Merge-on-Read)
- [ ] Time travel AS OF, rollback to snapshot
- [ ] Branches и tags (аудит, «prod» vs «experimental»)
- [ ] Metadata tables: `.snapshots`, `.files`, `.manifests`, …
- [ ] Clustering / Z-order (зачем рядом с partition)
- [ ] Concurrency & isolation (углубление)

---

## Точные файлы

### Документация

| Путь | Тема |
|------|------|
| [`docs/iceberg/schema-evolution.md`](../iceberg/schema-evolution.md) | Эволюция схемы |
| [`docs/iceberg/partition-evolution.md`](../iceberg/partition-evolution.md) | Партиции |
| [`docs/iceberg/row-level-updates.md`](../iceberg/row-level-updates.md) | CoW / MoR |
| [`docs/iceberg/time-travel.md`](../iceberg/time-travel.md) | Time travel |
| [`docs/iceberg/branching-tagging.md`](../iceberg/branching-tagging.md) | Branches / tags |
| [`docs/iceberg/metadata-tables.md`](../iceberg/metadata-tables.md) | Metadata tables |
| [`docs/iceberg/clustering-zorder.md`](../iceberg/clustering-zorder.md) | Clustering |
| [`docs/iceberg/concurrency-and-isolation.md`](../iceberg/concurrency-and-isolation.md) | Изоляция |

### SQL

| Путь | Тема |
|------|------|
| [`lakehouse/sql/iceberg/04_schema_evolution_demo.sql`](../../lakehouse/sql/iceberg/04_schema_evolution_demo.sql) | ADD/RENAME |
| [`lakehouse/sql/iceberg/05_time_travel_demo.sql`](../../lakehouse/sql/iceberg/05_time_travel_demo.sql) | AS OF / snapshots |
| [`lakehouse/sql/iceberg/06_partitioning_evolution.sql`](../../lakehouse/sql/iceberg/06_partitioning_evolution.sql) | SET PARTITION SPEC |
| [`lakehouse/sql/iceberg/07_cow_mor_updates.sql`](../../lakehouse/sql/iceberg/07_cow_mor_updates.sql) | MERGE / DELETE / режимы |
| [`lakehouse/sql/iceberg/08_branching_tagging.sql`](../../lakehouse/sql/iceberg/08_branching_tagging.sql) | Branches, tags |
| [`lakehouse/sql/iceberg/10_clustering_zorder.sql`](../../lakehouse/sql/iceberg/10_clustering_zorder.sql) | Sort / Z-order |
| [`lakehouse/sql/iceberg/11_metadata_tables.sql`](../../lakehouse/sql/iceberg/11_metadata_tables.sql) | Metadata tables |
| [`lakehouse/sql/iceberg/12_acid_concurrency_notes.sql`](../../lakehouse/sql/iceberg/12_acid_concurrency_notes.sql) | Concurrency notes |

---

## Hands-on (практика)

### Упражнение A — Schema evolution MarketPulse

1. `schema-evolution.md` + `04_schema_evolution_demo.sql`.
2. **Сценарий:** в каталог товаров добавили `brand_id` и переименовали колонку цены.
3. **Ответь:** почему старые Parquet не нужно сразу переписывать? что видит reader со старым snapshot?

### Упражнение B — Partition evolution

1. `06_partitioning_evolution.sql` + `partition-evolution.md`.
2. **Ответь:** чем hidden partitioning Iceberg удобнее «папок» Hive? что значит evolution spec для уже записанных данных?

### Упражнение C — CoW vs MoR

1. `row-level-updates.md` + `07_cow_mor_updates.sql`.
2. Заполни сравнение:

| | CoW | MoR |
|--|-----|-----|
| Цена записи | | |
| Цена чтения | | |
| Типичный кейс PolyLake | | |

3. **TransitPulse:** коррекция тарифа поездки — какой режим ближе и почему?

### Упражнение D — Time travel TransitPulse

1. `05_time_travel_demo.sql` + `time-travel.md`.
2. **Сценарий:** «покажи trips как вчера в 18:00» / откат после плохого ingest.
3. **Свяжи** с metadata: какой snapshot id смотреть в `.snapshots` (`11`).

### Упражнение E — Branches / tags

1. `08_branching_tagging.sql` + статья.
2. **Ответь:** branch для экспериментального backfill MarketPulse vs tag `audit-2026-Q1` — в чём разница семантики?

### Упражнение F — Clustering

1. `10_clustering_zorder.sql` + `clustering-zorder.md`.
2. **SensorGrid:** multi-column filter `(device_id, metric)` — partition alone vs Z-order?

### Упражнение G — Metadata tables drill

Пройди запросы в `11_metadata_tables.sql` (или проговори результат каждого). Свяжи с architecture из фазы 05.

---

## Продуктовые сценарии

| Домен | Фокус |
|-------|-------|
| **MarketPulse** | Schema evolution витрины каталога; branch для пробного MERGE возвратов |
| **TransitPulse** | Time travel расследования поездки; MoR/CoW коррекции |
| **SensorGrid** | Partition by day/hour + clustering; metadata `.files` для «почему slow scan» |

---

## Self-check / вопросы к интервью

1. Какие изменения схемы безопасны без rewrite?
2. Partition evolution переписывает историю?
3. CoW vs MoR — 60 секунд чётко.
4. Как сделать time travel и чем риск хранить все snapshots вечно?
5. Branch vs tag.
6. Зачем metadata tables на собеседовании (отладка layout)?
7. Z-order vs PARTITION BY — ортогональны или замена?

---

## Exit criteria

- [ ] Разобрал SQL `04`–`08`, `10`–`12` (run или dry-run с конспектом)
- [ ] Сравнение CoW/MoR своими словами + доменный пример
- [ ] Демо-рассказ time travel на TransitPulse (2–3 мин)
- [ ] Можешь назвать ≥5 metadata tables и зачем каждая
- [ ] Понимаешь, что expire snapshots ещё не делал — это фаза 07

**Следующая фаза:** [`07-iceberg-maintenance-engines-ch-integration.md`](07-iceberg-maintenance-engines-ch-integration.md)
