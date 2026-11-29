-- =============================================================================
-- 04_schema_evolution_demo.sql — schema evolution (эволюция схемы без перезаписи данных)
-- Зачем: ADD/RENAME/ALTER TYPE/DROP колонок — metadata-only изменения в Iceberg.
-- Домены: MarketPulse (+ краткие аналоги TransitPulse / SensorGrid)
-- Документация: docs/iceberg/schema-evolution.md
-- =============================================================================

-- v2: новые атрибуты каталога (metadata-only)
ALTER TABLE marketpulse.product_catalog
  ADD COLUMNS (
    brand STRING COMMENT 'Бренд продавца / производителя',
    is_digital BOOLEAN COMMENT 'Цифровой товар без доставки'
  );

-- v3: rename для выравнивания с OLTP (field ID сохраняется)
ALTER TABLE marketpulse.product_catalog
  RENAME COLUMN title TO product_name;

-- v4: добавить счётчик и расширить тип (после отдельного ADD views INT в промежуточной версии)
ALTER TABLE marketpulse.product_catalog
  ADD COLUMNS (views INT);

ALTER TABLE marketpulse.product_catalog
  ALTER COLUMN views TYPE BIGINT;

-- v5: убрать legacy-поле (логически; физика очистится после rewrite)
ALTER TABLE marketpulse.product_catalog
  ADD COLUMNS (legacy_merchant_code STRING);

ALTER TABLE marketpulse.product_catalog
  DROP COLUMN legacy_merchant_code;

-- Проверка схемы
DESCRIBE EXTENDED marketpulse.product_catalog;

-- TransitPulse / SensorGrid — короткие аналоги
ALTER TABLE transitpulse.trips
  ADD COLUMNS (payment_method STRING);

ALTER TABLE sensorgrid.telemetry
  ADD COLUMNS (battery_pct DOUBLE);
