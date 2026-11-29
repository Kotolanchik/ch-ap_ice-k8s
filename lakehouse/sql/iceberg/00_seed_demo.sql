-- =============================================================================
-- 00_seed_demo.sql — минимальные INSERT для e2e после 01–03
-- Зачем: дать данные для time travel / MERGE / metadata / maintenance без внешних landing.
-- Движок: Spark SQL / Iceberg. Запускать ПОСЛЕ 01, 02, 03.
-- =============================================================================

-- TransitPulse
INSERT INTO transitpulse.trips VALUES
  ('tp-demo-001', 'drv-1', 'rid-1', 1,
   TIMESTAMP '2026-11-29 10:00:00', TIMESTAMP '2026-11-29 10:25:00',
   1500, 'USD', 'COMPLETED', 1.0, TIMESTAMP '2026-11-29 10:25:00'),
  ('tp-demo-002', 'drv-2', 'rid-2', 1,
   TIMESTAMP '2026-11-29 11:00:00', TIMESTAMP '2026-11-29 11:40:00',
   2200, 'USD', 'COMPLETED', 1.2, TIMESTAMP '2026-11-29 11:40:00');

INSERT INTO transitpulse.trip_corrections VALUES
  ('corr-1', 'tp-demo-001', 1500, 1400, 'fare_dispute', 'op-1',
   TIMESTAMP '2026-11-29 15:00:00');

INSERT INTO transitpulse.gps_points VALUES
  ('tp-demo-001', TIMESTAMP '2026-11-29 10:05:00', 55.75, 37.62, 8.5, 1),
  ('tp-demo-001', TIMESTAMP '2026-11-29 10:10:00', 55.76, 37.63, 9.0, 1);

-- MarketPulse
INSERT INTO marketpulse.product_catalog VALUES
  (1001, 'SKU-A', 'Demo Widget', 999, 10, TIMESTAMP '2026-11-29 09:00:00');

INSERT INTO marketpulse.orders VALUES
  (5001, 42, 'US', TIMESTAMP '2026-11-29 12:00:00', 'PAID', 999, 0,
   TIMESTAMP '2026-11-29 12:00:00');

INSERT INTO marketpulse.clicks VALUES
  (9001, 42, 1001, 'camp-a', TIMESTAMP '2026-11-29 11:55:00'),
  (9002, 43, 1001, 'camp-a', TIMESTAMP '2026-11-29 11:56:00');

-- SensorGrid
INSERT INTO sensorgrid.telemetry VALUES
  ('dev-1', 'eu', TIMESTAMP '2026-11-28 14:30:00', 'temperature', 21.5, 1, '1.0.0'),
  ('dev-1', 'eu', TIMESTAMP '2026-11-28 14:45:00', 'temperature', 0.0, 0, '1.0.0'),
  ('dev-2', 'eu', TIMESTAMP '2026-11-29 08:00:00', 'humidity', 55.0, 1, '1.0.0');
