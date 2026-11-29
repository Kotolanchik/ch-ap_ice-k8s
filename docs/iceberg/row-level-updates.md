# Обновления на уровне строк (row-level updates — точечные UPDATE/DELETE)

Iceberg изначально силён в **immutable append** (дописывание без изменения старых файлов). Обновления/удаления строк поддерживаются через модели **Copy-on-Write (CoW)** (копия при записи — переписываются затронутые data files) и **Merge-on-Read (MoR)** (слияние при чтении — delete files + данные) в **format v2+** **delete files** (файлы удалений — метки строк для MoR).

### Быстрый выбор (PolyLake)

| Сигнал | Режим | Таблица-пример |
|--------|-------|----------------|
| Пишем редко, читаем часто | **CoW** | `marketpulse.product_catalog` |
| CDC / частые правки / refunds | **MoR** | `marketpulse.orders`, `transitpulse.trips` |
| Массовый DELETE по партиции | CoW rewrite или INSERT OVERWRITE partition | `sensorgrid.telemetry` (час) |
| Аудит без физического DELETE | Append-only correction table | `transitpulse.trip_corrections` |

Практика: `lakehouse/sql/iceberg/07_cow_mor_updates.sql`.

---

## Copy-on-Write (CoW)

При UPDATE/DELETE переписываются **целые data files**, затронутые изменением. Читатель видит только data files — без delete files.

| Плюсы | Минусы |
|-------|--------|
| Простое и быстрое чтение | Дорогая запись при точечных апдейтах |
| Меньше сложность reader | Amplification: 1 строка → rewrite большого файла |

**Когда:** редкие batch-коррекции, таблицы читают чаще, чем пишут точечно.

**MarketPulse `product_catalog`:** ночной batch обновляет цены пачками → CoW приемлем.

---

## Merge-on-Read (MoR)

Вместо немедленного rewrite пишутся **delete files** (и/или delta), а readers на чтении **применяют** удаления/обновления.

| Плюсы | Минусы |
|-------|--------|
| Дешёвые частые upserts/deletes | Медленнее read (merge deletes) |
| Хорошо для streaming corrections | Нужен периодический compaction/apply |

**Когда:** частые точечные правки, CDC, споры, возвраты.

---

## Position deletes vs Equality deletes

### Position deletes

Указывают: *«удали строку в файле X на позиции Y»* (file path + row position).

- Точные, эффективные при известном layout.
- Типичны после планирования delete в Spark, когда engine знает позиции.

### Equality deletes

Указывают: *«удали все строки, где `order_id = …` (и опционально другие поля)»*.

- Удобны для CDC: «удали ключ», не зная position.
- Дороже на чтении: нужно сопоставлять по значениям колонок.
- Требуют, чтобы delete-колонки читались/сравнивались корректно.

На собесе: **position = указатель на физическую строку; equality = предикат по бизнес-ключу**.

---

## MERGE INTO (типичный SQL)

```sql
MERGE INTO polylake.marketpulse.orders t
USING (
  SELECT order_id, status, refunded_cents, updated_at
  FROM stage_order_updates
) s
ON t.order_id = s.order_id
WHEN MATCHED AND s.status = 'REFUNDED' THEN
  UPDATE SET status = s.status,
             refunded_cents = s.refunded_cents,
             updated_at = s.updated_at
WHEN MATCHED AND s.status = 'CANCELLED' THEN DELETE
WHEN NOT MATCHED THEN INSERT *;
```

Режим CoW/MoR зависит от table properties, например:

```sql
ALTER TABLE polylake.marketpulse.orders SET TBLPROPERTIES (
  'write.delete.mode' = 'merge-on-read',
  'write.update.mode' = 'merge-on-read',
  'write.merge.mode' = 'merge-on-read'
);
```

(Имена свойств уточняйте по версии Iceberg.)

---

## Продуктовые сценарии PolyLake

### TransitPulse — коррекции поездок

Оператор меняет `fare_cents` / `status` по спору.

- Частота: средне, всплески после сбоев тарификации.
- Рекомендация: **MoR** на `trips`, периодический rewrite position deletes.
- Параллельно пишите append-only `trip_corrections` для UI-аудита + time travel для срезов.

### MarketPulse — возвраты

`orders` / `order_items`: статус `REFUNDED`, частичные refunds.

- Высокая частота точечных UPDATE → **MoR + equality deletes** по `order_id` от CDC.
- Витрины CH: лучше ReplacingMergeTree/Collapsing из CDC, а lake держит полную историю.

### SensorGrid — калибровки

Иногда нужно «погасить» бракованные точки (`quality < 0`) за интервал.

- Диапазонный DELETE за час → может быть выгоднее **CoW rewrite** партиции дня, чем море equality deletes.
- Либо soft-flag колонка `is_invalid` (append-only) без физических deletes.

---

## Влияние на readers (Trino / ClickHouse)

- MoR: engine должен понимать delete files. Старые клиенты/неполные интеграции могут читать «грязно» или не поддерживать.
- После сильного накопления deletes — `rewrite_data_files` / apply, чтобы вернуть CoW-подобную физику.

Проверьте, что версия ClickHouse Iceberg reader поддерживает нужный delete mode (см. [clickhouse-iceberg.md](./clickhouse-iceberg.md)).

---

## Interview Q&A

**Q: Чем MoR отличается от просто «пометить deleted=true»?**  
A: Soft-flag — схема приложения. MoR — стандарт table format: delete files в спецификации, любые совместимые engines применяют одинаково.

**Q: Почему equality delete медленнее position?**  
A: Нужно сравнивать значения ключей по data files; position сразу указывает row.

**Q: CoW всегда быстрее на чтении?**  
A: Обычно да (нет merge deletes), пока файлы не раздуты; но write amplification может быть неприемлема.

**Q: Нужен ли PRIMARY KEY в Iceberg?**  
A: Как в RDBMS — нет. Есть identifier fields (опционально) для upsert-семантики в некоторых writers; уникальность не enforced как в Postgres.
