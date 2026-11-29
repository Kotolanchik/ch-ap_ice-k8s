# Schema evolution (эволюция схемы — изменение колонок без полного rewrite)

## Идея

Схема Iceberg — это набор **полей с устойчивыми field ID** (идентификаторы полей — устойчивы при rename/reorder), а не «колонка №3 в Parquet». Поэтому эволюция безопаснее, чем в классическом Hive:

| Операция | Iceberg | Типичный риск без field ID |
|----------|---------|----------------------------|
| ADD COLUMN | Да, обычно metadata-only | Старые файлы → NULL/default |
| DROP COLUMN | Да (логическое удаление) | Читатели не должны видеть поле |
| RENAME | Да, ID тот же | По позиции имя «переезжает» на чужие данные |
| REORDER | Да | Путаница позиций |
| TYPE PROMOTE | Ограниченно (widening) | Сужение типов опасно |

Большинство операций — **metadata-only**: старые data files не переписываются.

---

## Правила type promotion (запомнить)

Допустимые расширения (упрощённо):

- `int` → `long`
- `float` → `double`
- `decimal(P,S)` → `decimal(P',S)` при `P' >= P` (осторожно с scale)

Нельзя «просто так» сужать типы или менять семантику (`string` ↔ `int`). Для breaking changes — новая колонка + backfill / dual-read.

---

## MarketPulse: эволюция product catalog

Сценарий продукта: маркетплейс добавляет атрибуты товара без downtime ETL.

### v1 — запуск

```sql
CREATE TABLE polylake.marketpulse.product_catalog (
  product_id   BIGINT,
  sku          STRING,
  title        STRING,
  price_cents  BIGINT,
  category_id  INT,
  updated_at   TIMESTAMP
) USING iceberg
PARTITIONED BY (bucket(16, product_id));
```

### v2 — нужен бренд и признак digital goods

```sql
ALTER TABLE polylake.marketpulse.product_catalog
  ADD COLUMNS (
    brand STRING,
    is_digital BOOLEAN
  );
```

Старые строки: `brand` / `is_digital` = NULL (или default, если задан). Файлы v1 не трогаем.

### v3 — rename для единообразия с OLTP

```sql
ALTER TABLE polylake.marketpulse.product_catalog
  RENAME COLUMN title TO product_name;
```

Field ID прежнего `title` остаётся — Parquet footer со старым именем мапится через ID.

### v4 — promote счётчика просмотров

```sql
-- было views INT, стало много просмотров
ALTER TABLE polylake.marketpulse.product_catalog
  ALTER COLUMN views TYPE BIGINT;
```

### v5 — drop устаревшего поля

```sql
ALTER TABLE polylake.marketpulse.product_catalog
  DROP COLUMN legacy_merchant_code;
```

Данные могут физически остаться в старых файлах до rewrite; для читателей колонки уже нет.

Демо-SQL: `lakehouse/sql/iceberg/04_schema_evolution_demo.sql`.

---

## Как это выглядит для пайплайнов

1. **Writers** после ALTER пишут уже новую схему (с brand).
2. **Readers** (Trino / Spark / CH через Iceberg) получают актуальный schema из snapshot.
3. **ClickHouse hot path** (MergeTree витрина) — отдельная миграция: `ALTER TABLE ... ADD COLUMN` в CH **не связан** автоматически с Iceberg. Нужен контракт версий или view-слой.

Практический паттерн PolyLake:

- Iceberg `product_catalog` = system of record схемы каталога;
- CH `marketpulse.dim_product` обновляется ETL с явным mapping колонок.

---

## Совместимость читателей

| Изменение | Старый Spark job | Новый Trino dashboard |
|-----------|------------------|------------------------|
| ADD | Игнорирует новые поля | Видит новые |
| RENAME | Должен использовать новое имя через catalog | OK |
| DROP | Не должен SELECT дропнутое | OK |
| PROMOTE | Читает как wider type | OK |

Всегда прогоняйте **contract tests** на schema после merge DDL в CI.

---

## Ограничения и грабли

1. **Required fields:** добавление `NOT NULL` без default к непустой таблице — проблема; планируйте default или backfill.
2. **Nested types** (struct/list/map): эволюция сложнее — меняйте осторожно, знайте spec version.
3. **Два writer'а с разным ожиданием схемы** — оба должны брать schema из catalog, не хардкодить Avro schema локально.
4. **CH Materialized View** на старом наборе колонок не «подхватит» ADD автоматически.

---

## Interview Q&A

**Q: Почему rename безопасен в Iceberg, но опасен в CSV/Hive без ID?**  
A: Потому что колонки идентифицируются field ID в метаданных таблицы, а не только именем/позицией в файле.

**Q: Нужно ли compaction после ADD COLUMN?**  
A: Нет для корректности. Compaction — для производительности (мелкие файлы), не для schema evolution.

**Q: Как вернуть колонку после DROP?**  
A: Обычно ADD заново = **новый field ID**. Это не «undelete» старого поля. Для аудита используйте time travel / branches.

**Связь с доменами:** MarketPulse — главный пример; TransitPulse добавляет `surge_multiplier`; SensorGrid — `firmware_version` в telemetry.
