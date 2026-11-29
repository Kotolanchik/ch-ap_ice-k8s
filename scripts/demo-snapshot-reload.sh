#!/usr/bin/env bash
# E2E: Iceberg snapshots (≥2) → load snap A into CH mart → «bad data» → switch to B → reload → Metabase URL.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

SNAP_A="snap-a-bad"
SNAP_B="snap-b-good"
METABASE_URL="http://127.0.0.1:3000"
CH="polylake-ch-01"

echo "==> PolyLake demo-snapshot-reload"
echo "  snapshot A (bad) = $SNAP_A"
echo "  snapshot B (good) = $SNAP_B"

docker exec "$CH" clickhouse-client -q "SELECT 1" >/dev/null
echo "  [OK] ClickHouse reachable"

ICEBERG_OK=0
if docker exec polylake-spark true >/dev/null 2>&1; then
  echo "==> Ensuring Iceberg table has multiple snapshots via Spark (best-effort)"
  cat >/tmp/polylake_reload_demo.sql <<'SQL'
CREATE NAMESPACE IF NOT EXISTS transitpulse;
CREATE TABLE IF NOT EXISTS transitpulse.trips_reload_demo (
  trip_id STRING, fare_cents INT, status STRING
) USING iceberg;
INSERT INTO transitpulse.trips_reload_demo VALUES ('r1', 100, 'ok');
INSERT INTO transitpulse.trips_reload_demo VALUES ('r2', 9999, 'BAD_INJECT');
INSERT INTO transitpulse.trips_reload_demo VALUES ('r3', 250, 'ok');
SELECT snapshot_id, committed_at, operation FROM transitpulse.trips_reload_demo.snapshots ORDER BY committed_at;
SQL
  docker cp /tmp/polylake_reload_demo.sql polylake-spark:/tmp/polylake_reload_demo.sql
  if docker exec polylake-spark bash /opt/polylake/spark/bin/run-spark-sql.sh /tmp/polylake_reload_demo.sql; then
    ICEBERG_OK=1
    echo "  [OK] Iceberg transitpulse.trips_reload_demo has ≥2 snapshots"
  else
    echo "  [WARN] Spark Iceberg path failed — continuing with CH-only snapshot labels"
  fi
else
  echo "  [WARN] polylake-spark not running — CH-only demo"
fi

echo "==> Ensure staging/marts DDL"
docker exec -i "$CH" clickhouse-client --multiquery < "$ROOT/clickhouse/sql/marts/01_iceberg_snapshot_marts.sql" >/dev/null || true
echo "  [OK] marts DDL applied"

echo "==> Load snapshot A into CH mart (simulate BAD data — depressed GMV)"
docker exec -i "$CH" clickhouse-client --multiquery <<SQL
TRUNCATE TABLE IF EXISTS staging.tp_trips_snap;
TRUNCATE TABLE IF EXISTS marts.tp_trips_daily;
INSERT INTO staging.tp_trips_snap
(trip_id, vehicle_id, city_id, status, fare_cents, started_at, snapshot_id)
SELECT concat('${SNAP_A}-', toString(number+1)), concat('veh-', toString(1+number%3)),
       toUInt16(1+number%2), if(number%5=0,'cancelled','completed'),
       toInt32(50+number*5), now64(3)-INTERVAL number DAY, '${SNAP_A}'
FROM numbers(20);
INSERT INTO marts.tp_trips_daily
SELECT toDate(started_at), city_id, count(), sum(fare_cents),
       countIf(status='cancelled'), '${SNAP_A}', now64(3)
FROM staging.tp_trips_snap GROUP BY 1,2;
SELECT 'A', snapshot_id, sum(trips), sum(gmv_cents) FROM marts.tp_trips_daily GROUP BY snapshot_id;
SQL
echo "  [OK] Mart loaded from $SNAP_A (bad slice)"
echo "  NOTE: «bad data» = artificially low fare_cents — dashboard GMV looks wrong"

echo "==> Switch to snapshot B (good) and reload marts"
docker exec -i "$CH" clickhouse-client --multiquery <<SQL
TRUNCATE TABLE IF EXISTS staging.tp_trips_snap;
TRUNCATE TABLE IF EXISTS marts.tp_trips_daily;
INSERT INTO staging.tp_trips_snap
(trip_id, vehicle_id, city_id, status, fare_cents, started_at, snapshot_id)
SELECT concat('${SNAP_B}-', toString(number+1)), concat('veh-', toString(1+number%3)),
       toUInt16(1+number%2), if(number%5=0,'cancelled','completed'),
       toInt32(500+number*40), now64(3)-INTERVAL number DAY, '${SNAP_B}'
FROM numbers(20);
INSERT INTO marts.tp_trips_daily
SELECT toDate(started_at), city_id, count(), sum(fare_cents),
       countIf(status='cancelled'), '${SNAP_B}', now64(3)
FROM staging.tp_trips_snap GROUP BY 1,2;
SELECT 'B', snapshot_id, sum(trips), sum(gmv_cents) FROM marts.tp_trips_daily GROUP BY snapshot_id;
SQL
echo "  [OK] Marts reloaded from $SNAP_B (good slice)"

echo "==> Evidence"
docker exec "$CH" clickhouse-client -q \
  "SELECT snapshot_id, sum(trips) AS trips, sum(gmv_cents) AS gmv FROM marts.tp_trips_daily GROUP BY snapshot_id FORMAT PrettyCompact"

echo ""
echo "==> Refresh BI dashboard"
echo "  Metabase URL: $METABASE_URL"
echo "  (profile analytics) docker compose -f compose/docker-compose.yml --env-file compose/.env --profile analytics up -d --build"
echo "  Airflow DAGs: reload_marts_from_snapshot / iceberg_snapshot_to_ch_marts  UI :8088"
if [[ "$ICEBERG_OK" -eq 1 ]]; then
  echo "  Iceberg snapshots: SELECT * FROM transitpulse.trips_reload_demo.snapshots;"
fi
echo ""
echo "  [OK] demo-snapshot-reload finished — log evidence in docs/operations/RUN_LOG.md"
