-- Schema evolution (MarketPulse) — add column without rewrite
ALTER TABLE marketpulse.skus ADD COLUMN brand STRING;
ALTER TABLE marketpulse.skus ADD COLUMN weight_g INT;
-- Rename (Iceberg supports)
-- ALTER TABLE marketpulse.skus RENAME COLUMN title TO product_title;
