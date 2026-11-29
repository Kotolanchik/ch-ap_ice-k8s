-- =============================================================================
-- 02_create_marketpulse.sql — создание Iceberg-таблиц домена MarketPulse (e-commerce аналитика)
-- Зачем: каталог, заказы, позиции и клики — каркас озера для CDC и MERGE.
-- Движок: Spark SQL / Iceberg (табличный формат data lake)
-- Документация: docs/iceberg/schema-evolution.md, docs/iceberg/row-level-updates.md
-- =============================================================================

CREATE NAMESPACE IF NOT EXISTS marketpulse;

CREATE TABLE IF NOT EXISTS marketpulse.product_catalog (
  product_id   BIGINT,
  sku          STRING,
  title        STRING,
  price_cents  BIGINT,
  category_id  INT,
  updated_at   TIMESTAMP
) USING iceberg
PARTITIONED BY (bucket(16, product_id))
TBLPROPERTIES (
  'format-version' = '2',
  'write.format.default' = 'parquet',
  'write.parquet.compression-codec' = 'zstd'
);

CREATE TABLE IF NOT EXISTS marketpulse.orders (
  order_id       BIGINT,
  user_id        BIGINT,
  country        STRING,
  order_ts       TIMESTAMP,
  status         STRING,
  gmv_cents      BIGINT,
  refunded_cents BIGINT,
  updated_at     TIMESTAMP
) USING iceberg
PARTITIONED BY (days(order_ts), identity(country))
TBLPROPERTIES (
  'format-version' = '2',
  'write.format.default' = 'parquet',
  'write.delete.mode' = 'merge-on-read',
  'write.update.mode' = 'merge-on-read',
  'write.merge.mode' = 'merge-on-read'
);

CREATE TABLE IF NOT EXISTS marketpulse.order_items (
  order_id     BIGINT,
  product_id   BIGINT,
  qty          INT,
  price_cents  BIGINT,
  order_ts     TIMESTAMP
) USING iceberg
PARTITIONED BY (days(order_ts))
TBLPROPERTIES (
  'format-version' = '2',
  'write.format.default' = 'parquet'
);

CREATE TABLE IF NOT EXISTS marketpulse.clicks (
  click_id    BIGINT,
  user_id     BIGINT,
  product_id  BIGINT,
  campaign    STRING,
  ts          TIMESTAMP
) USING iceberg
PARTITIONED BY (days(ts))
TBLPROPERTIES (
  'format-version' = '2',
  'write.format.default' = 'parquet',
  'write.parquet.compression-codec' = 'zstd',
  'write.target-file-size-bytes' = '134217728'
);

CREATE TABLE IF NOT EXISTS marketpulse.returns (
  return_id    BIGINT,
  order_id     BIGINT,
  reason       STRING,
  amount_cents BIGINT,
  returned_at  TIMESTAMP
) USING iceberg
PARTITIONED BY (days(returned_at))
TBLPROPERTIES (
  'format-version' = '2',
  'write.format.default' = 'parquet'
);
