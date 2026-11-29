# Эволюция партиций (partition evolution — смена spec без полного rewrite) и hidden partitioning (скрытое партиционирование)

## Hidden partitioning

В Hive партиции часто **явные**: колонка `dt` в пути `.../dt=2026-11-29/`, и пользователь обязан писать `WHERE dt = ...`.

В Iceberg партиционирование задаётся **transforms** (трансформы — `days`, `bucket`, … над колонкой) над колонками источника; значения партиций **вычисляются** и хранятся в метаданных. Пользователь фильтрует по `event_ts`, а engine сам делает **partition pruning** (отсечение партиций по метаданным) по `days(event_ts)`.

```sql
CREATE TABLE polylake.sensorgrid.telemetry (
  device_id   STRING,
  event_ts    TIMESTAMP,
  metric      STRING,
  value       DOUBLE,
  quality     INT
) USING iceberg
PARTITIONED BY (days(event_ts), bucket(8, device_id));
```

Запрос:

```sql
SELECT avg(value)
FROM polylake.sensorgrid.telemetry
WHERE event_ts BETWEEN TIMESTAMP '2026-11-01' AND TIMESTAMP '2026-11-02'
  AND metric = 'temperature';
```

Не нужно знать, что физически данные лежат по суткам — **hidden** для SQL-пользователя, но видимо в metadata (`partition-spec`).

### Частые transforms

| Transform | Пример | Зачем |
|-----------|--------|-------|
| `years/months/days/hours` | `days(event_ts)` | Time bucketing |
| `bucket(N, col)` | `bucket(16, device_id)` | Равномерность |
| `truncate(W, col)` | `truncate(4, sku)` | Префиксы |
| `identity` | `identity(region)` | Как «обычная» партиция |

---

## Partition evolution (без полного rewrite)

**Проблема SensorGrid:** на старте писали `hours(event_ts)` — миллионы мелких партиций/файлов. Через полгода хотим `days(event_ts)`.

В Hive это часто значит: новая таблица + backfill. В Iceberg можно **добавить новый partition spec**; **старые данные остаются** со старым spec, новые пишутся с новым. Metadata знает несколько specs (spec-id).

```sql
-- Эволюция: убираем hours, переходим на days (синтаксис зависит от engine/версии)
ALTER TABLE polylake.sensorgrid.telemetry
  SET PARTITION SPEC (days(event_ts), bucket(8, device_id));
```

После эволюции:

- Historical files: old partition values (hourly).
- New writes: daily buckets.
- Queries: pruning работает по **всем** specs через manifests.

Полный rewrite **не обязателен** для корректности. Rewrite (compaction / `rewrite_data_files`) можно сделать позже, чтобы **переуложить** старые данные под новый spec и улучшить layout.

---

## SensorGrid: стратегия time bucketing

| Фаза продукта | Объём | Spec | Почему |
|---------------|-------|------|--------|
| Пилот (неделя) | GB | `hours(event_ts)` | Часовые дашборды, мало устройств |
| Рост региона | TB | `days(event_ts), bucket(8, device_id)` | Меньше партиций, лучше file sizes |
| Мульти-регион | десятки TB | `days(event_ts), identity(region), bucket(16, device_id)` | Изоляция регионов |

**Правило:** партиции должны помогать **типичным фильтрам**. SensorGrid почти всегда режет по времени и часто по device/region — значит time + bucket/identity.

Плохой выбор: партиция по `metric` (высокая cardinality / мелкие файлы) или по `value` (бессмысленно).

---

## Связь с другими доменами

**TransitPulse:** `days(trip_start_ts), bucket(16, city_id)` — отчёты по городу и суткам, GPS raw лучше отдельной таблицей с более грубым time bucket.

**MarketPulse:** `days(order_ts), identity(country)` — налоговые и витринные отчёты; `product_catalog` часто `bucket(N, product_id)` без времени.

---

## Sort order vs partition

- **Partition** — грубое отсечение файлов (pruning).
- **Sort order** (и Z-order в экосистеме) — порядок внутри файлов для min/max filtering и локальности.

Пример:

```sql
-- концептуально: партиции по дню, внутри файла сортировка по device_id
ALTER TABLE polylake.sensorgrid.telemetry
  WRITE ORDERED BY device_id, event_ts;
```

На собесе: «partition evolution ≠ sort evolution, но оба влияют на layout cost».

---

## Interview Q&A

**Q: Нужно ли переписывать все Parquet после смены partition spec?**  
A: Нет для корректности. Да — если хотите единый физический layout и максимальную эффективность pruning/compaction.

**Q: Чем hidden partitioning лучше `dt` колонки?**  
A: Пользователь не дублирует время в отдельном поле; меньше рассинхрона `event_ts` vs `dt`; transforms централизованы в spec.

**Q: Что будет, если партиций слишком много?**  
A: Метаданные и мелкие файлы раздуваются → деградация planning time. Лечится более грубым bucket'ом + compaction.

**Q: Identity partition — это «как Hive»?**  
A: Похоже по идее «значение = партиция», но всё равно через Iceberg manifests и field IDs, не через directory listing как единственный источник истины.
