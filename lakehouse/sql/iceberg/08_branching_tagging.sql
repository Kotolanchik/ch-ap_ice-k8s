-- =============================================================================
-- 08_branching_tagging.sql — branch (ветка таблицы) и tag (именованная метка snapshot)
-- Зачем: refs, эксперименты без порчи main, регуляторные срезы; идея Nessie-каталога.
-- Домены: TransitPulse / MarketPulse / SensorGrid. Предусловие: 01 + 00_seed
-- Документация: docs/iceberg/branching-tagging.md
-- =============================================================================

-- Текущие refs (Spark 3.5+ / Iceberg с refs API)
SELECT *
FROM transitpulse.trips.refs;

-- Создать ветку experiment (закомментировано — не все REST-каталоги хранят branches одинаково)
-- ALTER TABLE transitpulse.trips CREATE BRANCH experiment_fare_v2;

-- Append в ветку (синтаксис: table.branch_name)
-- INSERT INTO transitpulse.trips.branch_experiment_fare_v2
-- SELECT * FROM transitpulse.trips WHERE 1=0;

-- Тег на регуляторный срез (подставьте snapshot_id)
-- ALTER TABLE transitpulse.trips CREATE TAG regulator_q3_2026
--   AS OF VERSION 8394572918457293845;

-- MarketPulse: тег «чёрной пятницы»
-- ALTER TABLE marketpulse.orders CREATE TAG black_friday_2026_baseline;

-- Fast-forward / rollback (осторожно)
-- CALL system.fast_forward('transitpulse.trips', 'main', 'experiment_fare_v2');
-- CALL system.rollback_to_snapshot('transitpulse.trips', <snapshot_id_from_tag>);

SELECT snapshot_id, committed_at, operation
FROM marketpulse.orders.snapshots
ORDER BY committed_at DESC
LIMIT 10;
