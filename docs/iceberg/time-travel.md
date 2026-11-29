# Time travel (чтение данных на момент в прошлом), snapshot (снимок состояния таблицы) и rollback

## Snapshots

Каждый успешный **commit** таблицы создаёт **snapshot** — неизменяемую версию содержимого (ссылки на manifests → data/delete files).

Метаданные хранят:

- `snapshot_id`
- `parent_id` (линейная или ветвящаяся история)
- `timestamp_ms`
- `operation` (`append`, `overwrite`, `delete`, …)
- summary (кол-во добавленных файлов и т.д.)

Читатель выбирает snapshot явно или берёт **current** из **catalog** (каталог метаданных таблиц).

---

## As-of queries (запросы «на момент» — time travel в SQL)

### Spark SQL (типично)

```sql
-- по snapshot id
SELECT * FROM polylake.transitpulse.trips VERSION AS OF 8394572918457293845;

-- по timestamp
SELECT * FROM polylake.transitpulse.trips TIMESTAMP AS OF '2026-11-28 18:00:00';
```

### Trino

```sql
SELECT *
FROM polylake.transitpulse.trips
FOR TIMESTAMP AS OF TIMESTAMP '2026-11-28 18:00:00';
```

(Точный синтаксис зависит от версии коннектора — на собесе уточняйте engine.)

Системные таблицы:

```sql
SELECT * FROM polylake.transitpulse.trips.snapshots;
SELECT * FROM polylake.transitpulse.trips.history;
SELECT * FROM polylake.transitpulse.trips.files;
```

Демо: `lakehouse/sql/iceberg/05_time_travel_demo.sql`.

---

## Rollback

Откат = сделать предыдущий snapshot **текущим** (новый commit, указывающий на старое состояние), а не «стереть файлы».

```sql
CALL polylake.system.rollback_to_snapshot('transitpulse.trips', 8394572918457293845);
-- или rollback_to_timestamp
```

Важно:

- Rollback **не удаляет** более новые data files сразу — они становятся невидимы из current, пока не expire snapshots + orphan cleanup.
- Параллельные writer'ы могут конфликтовать — см. concurrency.

---

## TransitPulse: аудит правок поездок

Продуктовый кейс: пассажир оспорил тариф; оператор скорректировал `fare_cents` и `status` в silver-таблице `trips`. Через неделю комплаенс спрашивает: *какая была стоимость до коррекции?*

### Поток

1. Nightly job пишет append-only corrections в `trip_corrections` **и/или** делает MERGE в `trips`.
2. Каждый MERGE → новый snapshot.
3. Аудит:

```sql
-- состояние до инцидента
SELECT trip_id, fare_cents, status, updated_at
FROM polylake.transitpulse.trips
TIMESTAMP AS OF '2026-11-20 12:00:00'
WHERE trip_id = 'tp-9f3a…';

-- текущее
SELECT trip_id, fare_cents, status, updated_at
FROM polylake.transitpulse.trips
WHERE trip_id = 'tp-9f3a…';
```

4. Diff можно строить в Spark: join as-of vs current по `trip_id`.

### Зачем не только changelog-таблица

Changelog (`trip_corrections`) удобен для продуктового UI. Time travel нужен, когда:

- забыли записать correction event;
- нужно восстановить **всю** таблицу на момент (баг в batch job);
- регулятор просит «срез на дату», а не поток изменений.

Паттерн PolyLake: **и** audit table, **и** Iceberg snapshots с retention (например 30–90 дней).

---

## Retention и стоимость

Snapshots занимают место метаданными + удерживают data files от удаления.

| Политика | Пример TransitPulse |
|----------|---------------------|
| Короткий SLA дашбордов | expire старше 7 дней |
| Аудит споров по тарифу | 90 дней |
| Финансовый close MarketPulse | теги `tag/finance-2026-11` + долгий retention тега |

См. [compaction-and-maintenance.md](./compaction-and-maintenance.md) про `expire_snapshots`.

---

## Branches / tags vs time travel

- **Time travel** — движение по истории `main` (или текущей ветки).
- **Tag** — именованный указатель на snapshot («зафиксировали отчёт»).
- **Branch** — изолированная линия коммитов для экспериментов.

Для TransitPulse audit чаще хватает timestamp as-of + tag на «месячный close».

---

## Interview Q&A

**Q: Time travel читает старые файлы или хранит копии строк?**  
A: Читает те же immutable data files, на которые ссылался старый snapshot (пока их не удалили **maintenance** — expire/orphan cleanup).

**Q: Можно ли time travel после expire_snapshots?**  
A: Только к оставшимся snapshot'ам. Истёкшие — недоступны (файлы могут быть уже orphaned/removed).

**Q: Rollback vs DELETE FROM?**  
A: Rollback возвращает целое состояние таблицы к snapshot. DELETE — новый snapshot с delete files / rewrite.

**Q: Как связать с ClickHouse?**  
A: CH витрины обычно без Iceberg-time-travel; для аудита ходят в lake (Spark/Trino) или хранят отдельный audit MergeTree.
