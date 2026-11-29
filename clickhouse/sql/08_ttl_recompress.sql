-- 08 TTL RECOMPRESS (старые партиции — сильнее сжатие)
CREATE DATABASE IF NOT EXISTS demo;
DROP TABLE IF EXISTS demo.orders_ttl_recompress;

CREATE TABLE demo.orders_ttl_recompress
(
    order_id UInt64,
    created_at DateTime,
    amount Decimal(12, 2),
    payload String
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(created_at)
ORDER BY (created_at, order_id)
TTL
    created_at + INTERVAL 30 DAY RECOMPRESS CODEC(ZSTD(9)),
    created_at + INTERVAL 365 DAY DELETE;

INSERT INTO demo.orders_ttl_recompress
SELECT
    number,
    now() - INTERVAL (number % 120) DAY,
    100 + number % 5000,
    repeat('x', 128)
FROM numbers(3000);

SELECT
    partition,
    name,
    rows,
    data_compressed_bytes,
    data_uncompressed_bytes
FROM system.parts
WHERE database = 'demo' AND table = 'orders_ttl_recompress' AND active
ORDER BY partition;

ALTER TABLE demo.orders_ttl_recompress MATERIALIZE TTL;
