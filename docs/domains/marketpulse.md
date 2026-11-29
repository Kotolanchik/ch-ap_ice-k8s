# MarketPulse — Marketplace Domain

Маркетплейс: заказы, продавцы, SKU, цены, справочники (dictionaries).

## Entities

| Entity | Description | Key fields |
|--------|-------------|------------|
| **order** | Заказ | `order_id`, `buyer_id`, `seller_id`, `status`, `ordered_at`, `total_cents`, `currency` |
| **order_item** | Позиция | `order_id`, `sku_id`, `qty`, `unit_price_cents` |
| **seller** | Продавец | `seller_id`, `name`, `country`, `rating` |
| **sku** / **product** | Товар | `sku_id`, `title`, `category`, `seller_id` |
| **price_point** | История цены | `sku_id`, `ts`, `price_cents`, `promo` |
| **currency** | Справочник валют | `code`, `rate_to_usd` |

## Pipelines

```
generators → orders/products JSON
          → Redpanda marketpulse.orders
          → MinIO raw/marketpulse/
          → CH facts + dictionaries (sellers, skus)
Iceberg: warehouse.marketpulse.orders, order_items, price_history
```

1. **Dimensional** — sellers/SKUs как словари или SCD в Iceberg.
2. **Facts** — orders в MergeTree / ReplacingMergeTree по статусу.
3. **Prices** — append-only time series; CH projection или MV на last price.

## ClickHouse (planned)

```sql
CREATE DATABASE IF NOT EXISTS marketpulse;

CREATE TABLE marketpulse.orders
(
    order_id     UUID,
    buyer_id     String,
    seller_id    String,
    status       LowCardinality(String),
    ordered_at   DateTime64(3, 'UTC'),
    total_cents  Int64,
    currency     FixedString(3)
)
ENGINE = ReplacingMergeTree(ordered_at)
PARTITION BY toYYYYMM(ordered_at)
ORDER BY (seller_id, order_id);

-- Dictionary example (source = CH table or HTTP)
-- CREATE DICTIONARY marketpulse.dict_sellers (...);
```

## Dictionaries — interview focus

| Dict | LAYOUT | Source idea |
|------|--------|-------------|
| `dict_sellers` | HASHED | `marketpulse.sellers` |
| `dict_skus` | COMPLEX_KEY_HASHED | sku_id |
| `dict_fx` | HASHED | currency rates |

`dictGet('marketpulse.dict_sellers', 'country', seller_id)` в отчётах без JOIN.

## Iceberg tables (planned)

| Table | Partition | Notes |
|-------|-----------|-------|
| `marketpulse.orders` | `days(ordered_at)` | facts |
| `marketpulse.order_items` | `days(ordered_at)` | explode line items |
| `marketpulse.price_history` | `months(ts)`, bucket sku | compact often |

## Generators & seeds

- Generator: `data/generators/marketpulse_gen.py`
- Seeds: `data/seeds/marketpulse/` (`orders.json`, `products.csv`, `sellers.json`)

## Interview angles

- Dictionaries vs JOIN — latency и обновление.
- ReplacingMergeTree для статусов заказа (`pending` → `paid` → `shipped`).
- SummingMergeTree / AggregatingMergeTree для GMV по дням.
- Projections на `(category, ordered_at)` vs отдельная MV.
- FX: FixedString(3) + dict rates.
