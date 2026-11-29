-- Time travel (TransitPulse audit)
-- Spark:
-- SELECT * FROM transitpulse.trips TIMESTAMP AS OF '2026-01-15 12:00:00';
-- SELECT * FROM transitpulse.trips VERSION AS OF 12345678901234;
-- CALL system.rollback_to_snapshot('transitpulse.trips', 12345678901234);

-- Trino:
-- SELECT * FROM transitpulse.trips FOR TIMESTAMP AS OF TIMESTAMP '2026-01-15 12:00:00';
SELECT 'see comments for engine-specific time travel syntax' AS note;
