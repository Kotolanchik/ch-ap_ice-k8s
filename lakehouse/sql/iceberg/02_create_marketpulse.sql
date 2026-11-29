CREATE TABLE IF NOT EXISTS marketpulse.orders (
    order_id STRING,
    sku_id BIGINT,
    seller_id INT,
    buyer_id STRING,
    qty INT,
    amount_rub DECIMAL(14, 2),
    status STRING,
    created_at TIMESTAMP
)
USING iceberg
PARTITIONED BY (days(created_at));

CREATE TABLE IF NOT EXISTS marketpulse.skus (
    sku_id BIGINT,
    seller_id INT,
    category STRING,
    title STRING,
    price_rub DECIMAL(14, 2),
    updated_at TIMESTAMP,
    is_active BOOLEAN
)
USING iceberg;
