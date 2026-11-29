-- =============================================================================
-- 08_branching_tagging.sql — branch (ветка таблицы) и tag (именованная метка snapshot)
-- Зачем: refs, эксперименты без порчи main, регуляторные срезы; идея Nessie-каталога.
-- Домены: TransitPulse / MarketPulse / SensorGrid
-- Документация: docs/iceberg/branching-tagging.md
-- =============================================================================

-- Текущие refs (Spark 3.5+ / версия Iceberg с refs API)
SELECT *
FROM transitpulse.trips.refs;

-- Создать ветку experiment для новой модели тарифа (не трогая main)
-- ALTER TABLE transitpulse.trips CREATE BRANCH experiment_fare_v2;

-- Append в ветку (синтаксис: table@branch)
-- INSERT INTO transitpulse.trips.branch_experiment_fare_v2
-- SELECT * FROM staging.trips_v2;

-- Тег на регуляторный срез Q3
-- ALTER TABLE transitpulse.trips CREATE TAG regulator_q3_2026
--   AS OF VERSION 8394572918457293845;

-- MarketPulse: тег «чёрной пятницы» для воспроизводимой аналитики
-- ALTER TABLE marketpulse.orders CREATE TAG black_friday_2026_baseline;

-- Fast-forward main после успеха A/B (псевдокод — зависит от движка)
-- CALL system.fast_forward('transitpulse.trips', 'main', 'experiment_fare_v2');

-- Nessie (отдельный catalog): ветка namespace для SensorGrid backfill
-- CREATE BRANCH sensorgrid.backfill_2026 IN nessie;
-- Spark: catalog опция ref=backfill_2026

-- Откат к тегу (осторожно)
-- CALL system.rollback_to_snapshot('transitpulse.trips', <snapshot_id_from_tag>);

SELECT snapshot_id, committed_at, operation
FROM marketpulse.orders.snapshots
ORDER BY committed_at DESC
LIMIT 10;