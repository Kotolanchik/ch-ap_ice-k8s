# Dictionaries (словари) в ClickHouse

## Концепция

**Dictionary** — in-memory (или кэшируемый) key-value справочник для быстрого enrichment: `dictGet`, `dictGetOrDefault`, `dictHas`. Обновляется по `LIFETIME`, не требует JOIN к большой таблице измерений на каждый запрос.

Идеальный fit для **MarketPulse**: SKU → category, brand, seller tier.

Runnable: [`clickhouse/sql/11_dictionaries.sql`](../../clickhouse/sql/11_dictionaries.sql)

---

## Зачем вместо JOIN

| JOIN к dim-таблице | Dictionary |
|--------------------|------------|
| Гибкий SQL | O(1)/hash lookup |
| Всегда свежие данные на диске | lifetime lag |
| Тяжелее на больших fact | меньше CPU на enrichment |
| Хорош для редких запросов | идеален для постоянных атрибутов |

На собеседовании: «словари — для относительно стабильных измерений с частым lookup».

---

## Источники (SOURCE)

### CLICKHOUSE

```sql
SOURCE(CLICKHOUSE(
    HOST 'localhost' PORT 9000
    USER 'default' PASSWORD ''
    DB 'demo' TABLE 'mp_sku_dim'
))
```

Или локально без host — чтение из таблицы того же кластера.

### HTTP

```sql
SOURCE(HTTP(
    URL 'http://catalog:8080/sku_dict'
    FORMAT 'JSONEachRow'
))
```

Внешний pricing/catalog сервис MarketPulse.

### FILE

```sql
SOURCE(FILE(
    path '/var/lib/clickhouse/user_files/sku.csv'
    format CSV
))
```

Локальные выгрузки, air-gapped стенды PolyLake.

Другие источники (знать названия): MYSQL, POSTGRESQL, MONGODB, REDIS, CASSANDRA, AZURE, S3 — зависят от сборки.

---

## LAYOUTS

| Layout | Смысл | Когда |
|--------|-------|-------|
| `FLAT` | массив по UInt-ключу | плотные UInt ключи |
| `HASHED` | hash-map | обычные справочники |
| `HASHED_ARRAY` | arrays of attrs | много атрибутов |
| `CACHE` | LRU cache | огромный dim, не влезает целиком |
| `COMPLEX_KEY_HASHED` | составной ключ | `(tenant_id, sku_id)` |
| `COMPLEX_KEY_CACHE` | cache + complex key | мультитенант marketplace |
| `RANGE_HASHED` | ключ + диапазон дат | SCD type 2 цены |
| `IP_TRIE` | IP → geo | TransitPulse geo-IP редко |
| `SPARSE_HASHED` | экономия памяти | очень большие hashed |

**MarketPulse multi-tenant:**

```sql
LAYOUT(COMPLEX_KEY_HASHED())
```

ключ `(shop_id, sku_code)`.

---

## LIFETIME

```sql
LIFETIME(MIN 300 MAX 600)
```

Словарь перезагружается случайно в окне [MIN, MAX] секунд (сглаживание thundering herd).

- `LIFETIME(0)` — без автообновления (только явный RELOAD)
- Слишком маленький lifetime → давление на source
- Слишком большой → устаревшие категории/цены на витринах

```sql
SYSTEM RELOAD DICTIONARY demo.sku_dict;
```

---

## Пример MarketPulse: SKU / category

```sql
CREATE TABLE demo.mp_sku_dim
(
    sku_id UInt64,
    sku_name String,
    category_id UInt32,
    category_name String,
    brand LowCardinality(String)
)
ENGINE = MergeTree ORDER BY sku_id;

CREATE DICTIONARY demo.sku_dict
(
    sku_id UInt64,
    sku_name String,
    category_id UInt32,
    category_name String,
    brand String
)
PRIMARY KEY sku_id
SOURCE(CLICKHOUSE(DB 'demo' TABLE 'mp_sku_dim'))
LAYOUT(HASHED())
LIFETIME(MIN 60 MAX 120);

-- Enrichment кликов без JOIN
SELECT
    sku_id,
    dictGet('demo.sku_dict', 'category_name', sku_id) AS category,
    count() AS clicks
FROM demo.mp_clicks
GROUP BY sku_id, category;
```

`dictGetOrDefault('demo.sku_dict', 'brand', sku_id, 'UNKNOWN')` — безопасный fallback.

---

## COMPLEX_KEY

```sql
CREATE DICTIONARY demo.sku_by_shop
(
    shop_id UInt32,
    sku_code String,
    price Decimal(12, 2),
    is_active UInt8
)
PRIMARY KEY shop_id, sku_code
SOURCE(CLICKHOUSE(DB 'demo' TABLE 'mp_shop_sku'))
LAYOUT(COMPLEX_KEY_HASHED())
LIFETIME(MIN 120 MAX 300);

SELECT dictGet('demo.sku_by_shop', 'price', (shop_id, sku_code));
```

Для RANGE_HASHED — цены с `start_date`/`end_date` (SCD): «цена SKU на дату заказа».

---

## TransitPulse / SensorGrid use-cases

| Домен | Словарь | Ключ | Атрибуты |
|-------|---------|------|----------|
| TransitPulse | zones_dict | zone_id | city, surge_coeff, name |
| TransitPulse | driver_dict | driver_id | rating, fleet |
| SensorGrid | device_dict | device_id | site_id, model, calib |
| MarketPulse | sku_dict | sku_id | category, brand |

В incremental MV `dictGet` часто предпочтительнее JOIN к dim-таблице.

---

## Мониторинг словарей

```sql
SELECT
    name,
    status,
    element_count,
    bytes_allocated,
    query_count,
    hit_rate,
    found_rate,
    last_exception
FROM system.dictionaries;
```

Статусы: `LOADED`, `FAILED`, и т.д. `last_exception` — первый кандидат при «категории пустые».

---

## Антипаттерны

- Тащить в словарь гигантские текстовые описания (раздувает RAM)
- Lifetime 1 секунда к тяжёлому HTTP
- Использовать словарь как единственный source of truth без dim-таблицы
- FLAT layout на редких UInt64 с дырами → память
- Забыть complex_key и склеивать ключи строкой

---

## Вопросы на собеседовании

- Чем dictionary отличается от JOIN?
- Какие SOURCE вы знаете?
- HASHED vs CACHE vs COMPLEX_KEY_HASHED?
- Зачем MIN/MAX у LIFETIME?
- Как обновить словарь вручную?
- Как сделать SCD-цены (RANGE_HASHED)?
- Пример MarketPulse enrichment кликов.
- Что смотреть в system.dictionaries при ошибках?
- Можно ли dictGet в MV при INSERT из Kafka?
- Риски устаревания brand/category на дашборде.

## Связанные артефакты

- SQL: [`11_dictionaries.sql`](../../clickhouse/sql/11_dictionaries.sql)
- [joins-and-arrays.md](./joins-and-arrays.md), [materialize-views.md](./materialize-views.md)
