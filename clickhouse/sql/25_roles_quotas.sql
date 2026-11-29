-- =============================================================================
-- 25_roles_quotas.sql — роли, профили, квоты (ACCESS MANAGEMENT)
-- Домен: MarketPulse (изоляция seller), TransitPulse (read-only BI)
-- Документация: docs/clickhouse/security-quotas.md
-- Требуется право CREATE USER / ROLE (часто только default на локальном стенде).
-- =============================================================================

CREATE DATABASE IF NOT EXISTS polylake;

DROP TABLE IF EXISTS polylake.mp_orders_acl;

CREATE TABLE polylake.mp_orders_acl
(
    order_id UInt64,
    seller_id UInt64,
    amount Decimal(12, 2),
    created_at DateTime
)
ENGINE = MergeTree
ORDER BY (seller_id, order_id);

INSERT INTO polylake.mp_orders_acl VALUES
    (1, 100, 50.00, '2026-10-01 10:00:00'),
    (2, 100, 75.00, '2026-10-02 11:00:00'),
    (3, 200, 120.00, '2026-10-02 12:00:00');

-- Демо данных для default-пользователя
SELECT seller_id, count(), sum(amount) FROM polylake.mp_orders_acl GROUP BY seller_id;

-- ===== Требует ACCESS MANAGEMENT — блок может быть закомментирован =====
/*
CREATE ROLE IF NOT EXISTS marketpulse_seller_ro;
GRANT SELECT ON polylake.mp_orders_acl TO marketpulse_seller_ro;

CREATE SETTINGS PROFILE IF NOT EXISTS readonly_safe
SETTINGS readonly = 1, max_execution_time = 60;

CREATE QUOTA IF NOT EXISTS analyst_hourly
KEYED BY user_name
FOR INTERVAL 1 hour MAX queries = 1000 TO ALL;

CREATE ROW POLICY IF NOT EXISTS seller_100_only ON polylake.mp_orders_acl
AS restrictive
FOR SELECT USING seller_id = 100 TO marketpulse_seller_ro;

CREATE USER IF NOT EXISTS seller100_user IDENTIFIED BY 'change_me'
    DEFAULT ROLE marketpulse_seller_ro
    SETTINGS PROFILE readonly_safe;

GRANT marketpulse_seller_ro TO seller100_user;
*/

-- Просмотр текущих grants (для default)
SHOW GRANTS;