# Branches (ветки метаданных) и tags (именованные snapshot — закреплённый снимок таблицы)

## Зачем

Озеро без веток = все эксперименты на `main`. Для PolyLake это опасно:

- MarketPulse: тест новой логики атрибуции кликов;
- TransitPulse: эксперимент модели surge;
- SensorGrid: пробный QoS-фильтр телеметрии.

**Tag** — именованный snapshot (релизная метка).  
**Branch** — именованная линия коммитов (как git branch).

Модели:

1. **Iceberg table branches/refs** (встроенные refs в metadata таблицы).
2. **Nessie catalog** (каталог git-like — ветки/теги на уровне всего озера) — для многих таблиц сразу (catalog-level commits).

На собесе различайте: *table-level branch* vs *catalog-level branch (Nessie)*.

---

## Tags: «закрепить отчёт»

```sql
-- концептуальный пример Spark/Iceberg
ALTER TABLE polylake.marketpulse.orders CREATE TAG `finance_close_2026_11`
  AS OF VERSION 120938475;
```

Сценарий MarketPulse: после месячного close финансы ставят tag. ETL и аудиторы читают:

```sql
SELECT * FROM polylake.marketpulse.orders VERSION AS OF 'finance_close_2026_11';
```

**Expire snapshots** **не должен** сносить tagged refs (настройте **retention** — срок хранения истории — так, чтобы теги жили дольше обычной истории).

TransitPulse: tag `regulator_slice_2026_q3` на `trips` для регуляторного среза.

---

## Branches: изоляция экспериментов

```sql
ALTER TABLE polylake.transitpulse.trips CREATE BRANCH `surge_model_b`;

-- писать в ветку (синтаксис зависит от engine)
INSERT INTO polylake.transitpulse.trips.branch_surge_model_b ...;
```

Аналитики сравнивают `main` vs `surge_model_b` без порчи прод-дашбордов.

### Nessie-стиль (catalog)

```
nessie://main          — прод
nessie://dev/attrib-v2 — эксперимент MarketPulse attribution
```

Commit в Nessie может атомарно сдвинуть несколько таблиц (удобно для согласованных многотабличных релизов). Iceberg-only table branch обычно про одну таблицу.

---

## Workflow PolyLake (рекомендуемый рассказ)

1. Создать branch `experiment/…` от текущего prod snapshot.
2. Прогнать Spark job / backfill только в branch.
3. Проверить метрики в Trino (`main` vs branch).
4. Либо **fast-forward / merge** в main, либо бросить branch.
5. На успешном релизе — **tag**.

Никогда не экспериментировать compaction-стратегией только на main без backup tag.

---

## Связь с time travel

| Инструмент | Вопрос |
|------------|--------|
| Time travel | «Как было на main во вторник?» |
| Tag | «Как зафиксировали close ноября?» |
| Branch | «Что будет, если пересчитаем по модели B?» |

---

## Interview Q&A

**Q: Branch копирует все данные?**  
A: Нет. Как snapshots — copy-on-write метаданных; data files шарятся, пока не переписаны.

**Q: Чем Nessie лучше table branches?**  
A: Мульти-табличные атомарные «коммиты озера», привычная git UX для всего catalog.

**Q: Нужен ли Git для данных?**  
A: Git не хранит TB Parquet; branches/tags Iceberg/Nessie — про указатели на snapshots, не про git blob storage.
