-- =============================================================================
-- 16_versioned_collapsing.sql — VersionedCollapsingMergeTree (Sign + Version; CDC — события не по порядку)
-- Зачем: корректно сворачивать споры по поездкам, пришедшие out-of-order.
-- Домен: TransitPulse
-- =============================================================================



CREATE DATABASE IF NOT EXISTS polylake;

DROP TABLE IF EXISTS polylake.tp_dispute_state;

CREATE TABLE polylake.tp_dispute_state
(
    dispute_id UUID,
    trip_id UUID,
    status LowCardinality(String),
    amount Decimal(10, 2),
    Sign Int8,
    Version UInt64
)
ENGINE = VersionedCollapsingMergeTree(Sign, Version)
ORDER BY dispute_id;

-- События приходят не по порядку: сначала «выиграли» (v=2), потом отмена старого (v=1)
INSERT INTO polylake.tp_dispute_state VALUES
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', 'open',   50.00,  1, 1);

INSERT INTO polylake.tp_dispute_state VALUES
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', 'won',   0.00,  1, 2),
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', 'open',  50.00, -1, 1);

-- Сырая таблица (до merge видны все версии)
SELECT 'raw' AS mode, dispute_id, status, amount, Sign, Version
FROM polylake.tp_dispute_state
ORDER BY Version, Sign;

-- Актуальное состояние после логики движка
SELECT 'final' AS mode, dispute_id, status, amount, Sign, Version
FROM polylake.tp_dispute_state
FINAL
WHERE Sign = 1;

-- Принудительный merge для демо (не на проде в loop)
OPTIMIZE TABLE polylake.tp_dispute_state FINAL;

SELECT 'after_optimize' AS mode, dispute_id, status, amount, Sign, Version
FROM polylake.tp_dispute_state;